# main.tf — Linux + Windows VM lab on Azure, terraform-first.
#
# Mental model: on Azure EVERY resource lives inside a Resource Group (RG) — the
# RG is the lifecycle + scope boundary (delete the RG, every child dies; RBAC
# role assignments and locks attach at the RG). A Virtual Machine is NOT a
# self-contained object the way an EC2 instance feels: it is composed of
# separate resources Terraform wires together — a Network Interface (NIC), a
# Subnet inside a Virtual Network, an optional Public IP, an OS managed disk, and
# an image reference (publisher/offer/sku/version). This lab builds that graph
# once, then attaches a Linux VM (SSH-key auth, password disabled) and a Windows
# VM (password auth) to it so you see both admin-auth models side by side.
# `terraform fmt/validate/init` run offline; `plan/apply` need real Azure
# credentials (see .e2e/agnostic/*-require-creds.md).

locals {
  # Every resource carries these tags so a tag-filtered cleanup sweeps exactly
  # this lesson's resources. Azure tags are free-form key/value strings.
  common_tags = {
    course     = "devops-mastery"
    lesson     = var.lesson
    managed-by = "terraform"
  }
}

# The Resource Group — Azure's hard lifecycle + scope boundary. Deleting it
# deletes every resource declared below. There is no AWS/GCP equivalent that is
# REQUIRED on every resource: on Azure the RG name is a mandatory argument of
# almost every resource block.
resource "azurerm_resource_group" "lab" {
  name     = "starci-vm-lab-rg"
  location = var.location
  tags     = local.common_tags
}

# A Virtual Network + one Subnet — the NIC below must live in a subnet. The VNet
# is regional (unlike GCP's global VPC) and scoped to the RG.
resource "azurerm_virtual_network" "lab" {
  name                = "starci-vnet"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  address_space       = ["10.0.0.0/16"]
  tags                = local.common_tags
}

resource "azurerm_subnet" "lab" {
  name                 = "starci-subnet"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.0.1.0/24"]
}

# A Public IP so the Linux VM is reachable for the SSH smoke test. Standard SKU
# is Static-only; charged while allocated, so destroy after the lab.
resource "azurerm_public_ip" "linux" {
  name                = "starci-linux-pip"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

# The Network Interface (NIC) — a FIRST-CLASS resource on Azure, separate from
# the VM. A VM attaches NICs by ID via network_interface_ids; the NIC owns the
# private IP allocation and the optional public IP association. This decoupling
# is the Azure analogue of an AWS ENI, but here you ALWAYS declare it explicitly.
resource "azurerm_network_interface" "linux" {
  name                = "starci-linux-nic"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location

  # ip_configuration — binds the NIC into a subnet and assigns its private IP.
  # public_ip_address_id associates the Public IP above so the box is reachable.
  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.lab.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.linux.id
  }

  tags = local.common_tags
}

# The Linux VM. Each argument below maps 1:1 to a Registry argument and is
# explained line-by-line in the lesson body. Authentication is SSH-KEY ONLY:
# disable_password_authentication = true + an admin_ssh_key block, so there is
# no password to leak.
resource "azurerm_linux_virtual_machine" "lab" {
  # name — the name of the Linux Virtual Machine.
  name = "starci-linux-vm"
  # resource_group_name / location — the RG the VM lives in and its region.
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  # size — the SKU (CPU/RAM shape). Standard_B1s is a burstable free-eligible shape.
  size = var.vm_size
  # admin_username — the local administrator account name.
  admin_username = var.admin_username
  # network_interface_ids — the NIC(s) attached to this VM, referenced by ID.
  network_interface_ids = [azurerm_network_interface.linux.id]

  # disable_password_authentication — true means SSH key is the ONLY way in; no
  # password is set, so credential-stuffing against this box is impossible.
  disable_password_authentication = true

  # admin_ssh_key — the public key authorised for admin_username. public_key
  # must be ssh-rsa (>=2048-bit) or ssh-ed25519. The PRIVATE key never leaves
  # your machine.
  admin_ssh_key {
    username   = var.admin_username
    public_key = file(var.ssh_public_key_path)
  }

  # os_disk — the managed OS disk created from the image. caching ReadWrite is
  # the OS-disk default; storage_account_type Standard_LRS is the cheapest tier.
  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  # source_image_reference — the marketplace image: publisher/offer/sku/version.
  # Ubuntu 22.04 LTS Gen2. "latest" tracks the newest patched image so the VM is
  # not pinned to a stale build with unpatched CVEs.
  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  # identity — a System-Assigned Managed Identity. Azure creates a service
  # principal tied to this VM's lifecycle; code on the box gets short-lived
  # tokens via IMDS with NO secret in app config. This is Azure's answer to a
  # long-lived access key — you then grant it RBAC roles by object ID.
  identity {
    type = "SystemAssigned"
  }

  computer_name = "starci-linux"

  tags = local.common_tags
}

# A second Public IP + NIC for the Windows VM (kept separate so each VM has its
# own reachable address).
resource "azurerm_public_ip" "windows" {
  name                = "starci-windows-pip"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

resource "azurerm_network_interface" "windows" {
  name                = "starci-windows-nic"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.lab.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.windows.id
  }

  tags = local.common_tags
}

# The Windows VM — same NIC/OS-disk/image-reference shape, but PASSWORD auth.
# Note the contrast with the Linux VM: there is no disable_password_authentication
# (Windows always uses a password), and admin_password must meet Azure's
# complexity policy (12-123 chars, 3 of lower/upper/digit/special). The password
# is a sensitive variable passed via TF_VAR_windows_admin_password, never in code.
resource "azurerm_windows_virtual_machine" "lab" {
  name                = "starci-win-vm"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  size                = var.vm_size
  admin_username      = var.admin_username
  admin_password      = var.windows_admin_password

  network_interface_ids = [azurerm_network_interface.windows.id]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  # source_image_reference — Windows Server 2022 Datacenter Azure Edition (Gen2).
  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-datacenter-azure-edition"
    version   = "latest"
  }

  # computer_name — the Windows hostname. Windows caps this at 15 characters, so
  # it is set explicitly (shorter than the 'name' argument) to stay valid.
  computer_name = "starci-win"

  # provision_vm_agent — install the Azure VM Agent so extensions / managed
  # identity / patch orchestration work. Defaults to true; kept explicit.
  provision_vm_agent = true

  tags = local.common_tags
}
