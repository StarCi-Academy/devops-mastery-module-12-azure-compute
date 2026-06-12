locals {
  common_tags = {
    course     = "devops-mastery"
    lesson     = var.lesson
    managed-by = "terraform"
  }
}

# The Resource Group — Azure's hard lifecycle + scope boundary. Deleting it
# deletes every resource declared below (Scale Set, LB, autoscale setting).
resource "azurerm_resource_group" "lab" {
  name     = "starci-vmss-lab-rg"
  location = var.location
  tags     = local.common_tags
}

resource "azurerm_virtual_network" "lab" {
  name                = "starci-vmss-vnet"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  address_space       = ["10.0.0.0/16"]
  tags                = local.common_tags
}

resource "azurerm_subnet" "lab" {
  name                 = "starci-vmss-subnet"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.0.1.0/24"]
}

# Public IP fronting the Load Balancer (Standard SKU, required for VMSS).
resource "azurerm_public_ip" "lb" {
  name                = "starci-vmss-lb-pip"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

# The Standard Load Balancer — a single stable entry point in front of the
# elastic fleet. Instances come and go as autoscale acts; the LB VIP stays put.
resource "azurerm_lb" "lab" {
  name                = "starci-vmss-lb"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  sku                 = "Standard"

  frontend_ip_configuration {
    name                 = "public"
    public_ip_address_id = azurerm_public_ip.lb.id
  }

  tags = local.common_tags
}

resource "azurerm_lb_backend_address_pool" "lab" {
  name            = "starci-vmss-bepool"
  loadbalancer_id = azurerm_lb.lab.id
}

# The health probe — the LB tests each instance and routes only to healthy ones;
# the Scale Set uses its ID via health_probe_id to drive instance health.
resource "azurerm_lb_probe" "http" {
  name            = "http-probe"
  loadbalancer_id = azurerm_lb.lab.id
  protocol        = "Tcp"
  port            = 80
}

resource "azurerm_lb_rule" "http" {
  name                           = "http"
  loadbalancer_id                = azurerm_lb.lab.id
  protocol                       = "Tcp"
  frontend_port                  = 80
  backend_port                   = 80
  frontend_ip_configuration_name = "public"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.lab.id]
  probe_id                       = azurerm_lb_probe.http.id
}

# The Linux Virtual Machine Scale Set — the elastic fleet. NOTE: this is
# azurerm_linux_virtual_machine_scale_set; azurerm_virtual_machine_scale_set is
# DEPRECATED. Authentication is SSH-KEY ONLY (disable_password_authentication =
# true + an admin_ssh_key block). One template; Azure stamps `instances` copies.
resource "azurerm_linux_virtual_machine_scale_set" "lab" {
  name                = "starci-vmss"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  sku                 = var.vm_sku
  instances           = var.instances
  admin_username      = var.admin_username
  upgrade_mode        = "Manual"
  overprovision       = true
  health_probe_id     = azurerm_lb_probe.http.id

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

  network_interface {
    name    = "primary"
    primary = true

    ip_configuration {
      name                                   = "internal"
      primary                                = true
      subnet_id                              = azurerm_subnet.lab.id
      load_balancer_backend_address_pool_ids = [azurerm_lb_backend_address_pool.lab.id]
    }
  }

  identity {
    type = "SystemAssigned"
  }

  tags = local.common_tags
}

# The autoscale setting — the elasticity brain. It targets the Scale Set and
# adjusts instance count between min and max based on the Percentage CPU metric.
resource "azurerm_monitor_autoscale_setting" "lab" {
  name                = "starci-vmss-autoscale"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  target_resource_id  = azurerm_linux_virtual_machine_scale_set.lab.id
  enabled             = true

  profile {
    name = "cpu-based"

    capacity {
      minimum = var.min_instances
      maximum = var.max_instances
      default = var.min_instances
    }

    # Scale OUT: average CPU > 70% over 5 minutes → add one instance.
    rule {
      metric_trigger {
        metric_name        = "Percentage CPU"
        metric_resource_id = azurerm_linux_virtual_machine_scale_set.lab.id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
        operator           = "GreaterThan"
        threshold          = 70
      }

      scale_action {
        direction = "Increase"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT5M"
      }
    }

    # Scale IN: average CPU < 30% over 5 minutes → remove one instance.
    rule {
      metric_trigger {
        metric_name        = "Percentage CPU"
        metric_resource_id = azurerm_linux_virtual_machine_scale_set.lab.id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
        operator           = "LessThan"
        threshold          = 30
      }

      scale_action {
        direction = "Decrease"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT5M"
      }
    }
  }

  tags = local.common_tags
}
