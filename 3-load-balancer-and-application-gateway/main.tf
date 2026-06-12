locals {
  common_tags = {
    course     = "devops-mastery"
    lesson     = var.lesson
    managed-by = "terraform"
  }
}

# The Resource Group — Azure's hard lifecycle + scope boundary. Deleting it
# deletes every resource declared below (LB, App Gateway, VMs, network).
resource "azurerm_resource_group" "lab" {
  name     = "starci-lb-lab-rg"
  location = var.location
  tags     = local.common_tags
}

# ---------------------------------------------------------------------------
# Networking — one VNet, two subnets. The Application Gateway is special: it
# REQUIRES its own dedicated subnet (nothing else may live in it).
# ---------------------------------------------------------------------------
resource "azurerm_virtual_network" "lab" {
  name                = "starci-lb-vnet"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  address_space       = ["10.0.0.0/16"]
  tags                = local.common_tags
}

# Subnet for the backend VMs (and the internal L4 Load Balancer reaches them here).
resource "azurerm_subnet" "backend" {
  name                 = "starci-backend-subnet"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.0.1.0/24"]
}

# DEDICATED subnet for the Application Gateway — Azure forbids other resources here.
resource "azurerm_subnet" "appgw" {
  name                 = "starci-appgw-subnet"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.0.2.0/24"]
}

# ---------------------------------------------------------------------------
# Two backend Linux VMs. Each runs a tiny web server. In a real lab cloud-init
# would label them "app" and "api" so path routing is observable.
# ---------------------------------------------------------------------------
resource "azurerm_network_interface" "backend" {
  count               = 2
  name                = "starci-backend-nic-${count.index}"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.backend.id
    private_ip_address_allocation = "Dynamic"
  }

  tags = local.common_tags
}

resource "azurerm_linux_virtual_machine" "backend" {
  count                           = 2
  name                            = "starci-backend-vm-${count.index}"
  resource_group_name             = azurerm_resource_group.lab.name
  location                        = azurerm_resource_group.lab.location
  size                            = var.vm_size
  admin_username                  = var.admin_username
  network_interface_ids           = [azurerm_network_interface.backend[count.index].id]
  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(var.ssh_public_key_path)
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  # cloud-init installs nginx and serves the VM index so health probes pass and
  # round-robin is observable. Heredoc kept inline for a single-file lesson.
  custom_data = base64encode(<<-CLOUDINIT
    #cloud-config
    package_update: true
    packages: [nginx]
    runcmd:
      - echo "hello from backend-${count.index}" > /var/www/html/index.html
      - systemctl enable --now nginx
  CLOUDINIT
  )

  computer_name = "backend-${count.index}"
  tags          = local.common_tags
}

# ===========================================================================
# LAYER 4 — azurerm_lb (Standard). Transport-level: it forwards TCP/UDP by
# 5-tuple, it does NOT read the HTTP path. Pool + probe + rule are SEPARATE
# first-class resources (unlike AWS where they nest under one aws_lb).
# ===========================================================================
resource "azurerm_public_ip" "lb" {
  name                = "starci-lb-pip"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  allocation_method   = "Static"
  sku                 = "Standard" # Standard LB requires a Standard Static public IP
  tags                = local.common_tags
}

resource "azurerm_lb" "l4" {
  name                = "starci-l4-lb"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  sku                 = "Standard"

  frontend_ip_configuration {
    name                 = "public-frontend"
    public_ip_address_id = azurerm_public_ip.lb.id
  }

  tags = local.common_tags
}

# The backend pool is its OWN resource on Azure — members are attached by a
# separate association resource, not inlined into the LB.
resource "azurerm_lb_backend_address_pool" "l4" {
  name            = "starci-backend-pool"
  loadbalancer_id = azurerm_lb.l4.id
}

# Attach each VM's NIC ip_configuration into the L4 backend pool.
resource "azurerm_network_interface_backend_address_pool_association" "l4" {
  count                   = 2
  network_interface_id    = azurerm_network_interface.backend[count.index].id
  ip_configuration_name   = "internal"
  backend_address_pool_id = azurerm_lb_backend_address_pool.l4.id
}

# Health probe — the L4 LB only sends traffic to members that pass this.
resource "azurerm_lb_probe" "l4" {
  name                = "starci-tcp-probe"
  loadbalancer_id     = azurerm_lb.l4.id
  protocol            = "Tcp"
  port                = 80
  interval_in_seconds = 5
  number_of_probes    = 2
}

# The LB rule wires frontend port -> backend pool/port, gated by the probe.
resource "azurerm_lb_rule" "l4" {
  name                           = "starci-http-rule"
  loadbalancer_id                = azurerm_lb.l4.id
  frontend_ip_configuration_name = "public-frontend"
  protocol                       = "Tcp"
  frontend_port                  = 80
  backend_port                   = 80
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.l4.id]
  probe_id                       = azurerm_lb_probe.l4.id
  idle_timeout_in_minutes        = 4
  load_distribution              = "Default" # 5-tuple hash; SourceIP for stickiness
}

# ===========================================================================
# LAYER 7 — azurerm_application_gateway (Standard_v2). Application-level: it
# terminates HTTP, reads the URL PATH, and routes /app vs /api to different
# backend pools. Everything is ONE resource with nested named blocks wired by
# name (listener -> rule -> url_path_map -> pool/http_settings).
# ===========================================================================
resource "azurerm_public_ip" "appgw" {
  name                = "starci-appgw-pip"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

resource "azurerm_application_gateway" "l7" {
  name                = "starci-l7-appgw"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location

  sku {
    name     = "Standard_v2"
    tier     = "Standard_v2"
    capacity = 1
  }

  # The App Gateway lives in its own dedicated subnet (see azurerm_subnet.appgw).
  gateway_ip_configuration {
    name      = "appgw-ipconfig"
    subnet_id = azurerm_subnet.appgw.id
  }

  frontend_port {
    name = "http-port"
    port = 80
  }

  frontend_ip_configuration {
    name                 = "appgw-frontend"
    public_ip_address_id = azurerm_public_ip.appgw.id
  }

  # TWO backend pools so the path map can split traffic by URL.
  backend_address_pool {
    name         = "app-pool"
    ip_addresses = [azurerm_network_interface.backend[0].private_ip_address]
  }

  backend_address_pool {
    name         = "api-pool"
    ip_addresses = [azurerm_network_interface.backend[1].private_ip_address]
  }

  backend_http_settings {
    name                  = "http-settings"
    cookie_based_affinity = "Disabled"
    port                  = 80
    protocol              = "Http"
    request_timeout       = 30
  }

  http_listener {
    name                           = "http-listener"
    frontend_ip_configuration_name = "appgw-frontend"
    frontend_port_name             = "http-port"
    protocol                       = "Http"
  }

  # The URL path map IS the L7 routing brain: /app/* -> app-pool, /api/* ->
  # api-pool, everything else -> default (app-pool).
  url_path_map {
    name                               = "path-map"
    default_backend_address_pool_name  = "app-pool"
    default_backend_http_settings_name = "http-settings"

    path_rule {
      name                       = "app-rule"
      paths                      = ["/app/*"]
      backend_address_pool_name  = "app-pool"
      backend_http_settings_name = "http-settings"
    }

    path_rule {
      name                       = "api-rule"
      paths                      = ["/api/*"]
      backend_address_pool_name  = "api-pool"
      backend_http_settings_name = "http-settings"
    }
  }

  # PathBasedRouting binds the listener to the path map. priority is mandatory
  # on v2 SKUs (lower number = evaluated first).
  request_routing_rule {
    name               = "path-routing-rule"
    rule_type          = "PathBasedRouting"
    http_listener_name = "http-listener"
    url_path_map_name  = "path-map"
    priority           = 100
  }

  tags = local.common_tags
}
