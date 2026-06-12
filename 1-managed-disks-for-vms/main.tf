# main.tf — Managed disks for Azure VMs, terraform-first.
#
# Mental model: on Azure a disk is a STANDALONE resource (azurerm_managed_disk),
# not a sub-field of the VM. The OS disk is created inline with the VM and dies
# with it; a DATA disk is its own resource with its own lifecycle, ATTACHED to a
# VM by LUN via azurerm_virtual_machine_data_disk_attachment. Because the data
# disk is independent, you can snapshot it (azurerm_snapshot), restore a new disk
# from that snapshot (managed_disk create_option = "Copy"), detach it, resize it
# or move it to another VM — all without touching the VM. This lab builds one
# Linux VM, attaches an empty Premium data disk at LUN 0, snapshots it, then
# restores a disk from the snapshot and attaches it at LUN 1 so you see the full
# create -> attach -> snapshot -> restore cycle. `terraform fmt/validate/init`
# run offline; `plan/apply` need real Azure credentials.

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
# deletes every resource declared below, including the managed disks and the
# snapshot (so no orphaned disk keeps billing).
resource "azurerm_resource_group" "lab" {
  name     = "starci-disk-lab-rg"
  location = var.location
  tags     = local.common_tags
}

resource "azurerm_virtual_network" "lab" {
  name                = "starci-disk-vnet"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  address_space       = ["10.0.0.0/16"]
  tags                = local.common_tags
}

resource "azurerm_subnet" "lab" {
  name                 = "starci-disk-subnet"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.0.1.0/24"]
}

# A Public IP so the VM is reachable for the SSH smoke test (format/mount the
# attached data disk). Standard SKU is Static-only; charged while allocated.
resource "azurerm_public_ip" "lab" {
  name                = "starci-disk-pip"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = [var.zone]
  tags                = local.common_tags
}

resource "azurerm_network_interface" "lab" {
  name                = "starci-disk-nic"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.lab.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.lab.id
  }

  tags = local.common_tags
}

# The Linux VM. Its OS disk is declared INLINE (os_disk block) and shares the
# VM's lifecycle — it is created with the VM and deleted with it. Contrast this
# with the data disk below, which is a separate resource. The VM is pinned to a
# zone so its zonal data disks can live in the SAME zone (a hard Azure rule).
resource "azurerm_linux_virtual_machine" "lab" {
  name                  = "starci-disk-vm"
  resource_group_name   = azurerm_resource_group.lab.name
  location              = azurerm_resource_group.lab.location
  size                  = var.vm_size
  admin_username        = var.admin_username
  zone                  = var.zone
  network_interface_ids = [azurerm_network_interface.lab.id]

  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(var.ssh_public_key_path)
  }

  # os_disk — the managed OS disk, created INLINE with the VM. It is a managed
  # disk too, but its lifecycle is bound to the VM (deleted when the VM is). Use
  # a data disk (below) for anything you want to keep, snapshot or move.
  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  computer_name = "starci-disk"
  tags          = local.common_tags
}

# The DATA disk — a FIRST-CLASS azurerm_managed_disk resource, independent of any
# VM. create_option = "Empty" provisions a blank disk; storage_account_type picks
# the tier (Premium_LRS = high-IOPS SSD). Because it is standalone, it survives
# the VM, can be detached, snapshotted, resized or re-attached elsewhere.
resource "azurerm_managed_disk" "data" {
  name                 = "starci-data-disk"
  resource_group_name  = azurerm_resource_group.lab.name
  location             = azurerm_resource_group.lab.location
  storage_account_type = var.data_disk_storage_account_type
  create_option        = "Empty"
  disk_size_gb         = var.data_disk_size_gb
  zone                 = var.zone
  tags                 = local.common_tags
}

# Attach the empty data disk to the VM at LUN 0. The attachment is its OWN
# resource (not a field of the VM): managed_disk_id + virtual_machine_id + a lun
# unique within the VM. Detaching = deleting this resource, leaving the disk
# intact. caching ReadWrite is the default for a general-purpose data disk.
resource "azurerm_virtual_machine_data_disk_attachment" "data" {
  managed_disk_id    = azurerm_managed_disk.data.id
  virtual_machine_id = azurerm_linux_virtual_machine.lab.id
  lun                = 0
  caching            = "ReadWrite"
}

# A SNAPSHOT of the data disk — a point-in-time copy you can restore from. It is
# its own resource with its own lifecycle. create_option = "Copy" copies an
# existing disk referenced by source_resource_id. incremental_enabled = true
# stores only the delta since the last snapshot (cheaper than a full snapshot).
resource "azurerm_snapshot" "data" {
  name                = "starci-data-snapshot"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  create_option       = "Copy"
  source_resource_id  = azurerm_managed_disk.data.id
  incremental_enabled = true
  tags                = local.common_tags

  # Snapshot AFTER the disk is attached and (in a real run) formatted, so the
  # restore demonstrates a recoverable filesystem.
  depends_on = [azurerm_virtual_machine_data_disk_attachment.data]
}

# A disk RESTORED from the snapshot — proves the snapshot is recoverable.
# create_option = "Copy" with source_resource_id pointing at the snapshot
# materialises a brand-new managed disk holding the snapshot's data. Its size
# must be >= the snapshot's source size.
resource "azurerm_managed_disk" "restored" {
  name                 = "starci-restored-disk"
  resource_group_name  = azurerm_resource_group.lab.name
  location             = azurerm_resource_group.lab.location
  storage_account_type = "StandardSSD_LRS"
  create_option        = "Copy"
  source_resource_id   = azurerm_snapshot.data.id
  disk_size_gb         = var.data_disk_size_gb
  zone                 = var.zone
  tags                 = local.common_tags
}

# Attach the restored disk to the SAME VM at LUN 1 (a different LUN, since LUN 0
# is taken). In production you would more often attach a restored disk to a new
# VM; here we reuse the VM to keep the lab to one box and prove the LUN model.
resource "azurerm_virtual_machine_data_disk_attachment" "restored" {
  managed_disk_id    = azurerm_managed_disk.restored.id
  virtual_machine_id = azurerm_linux_virtual_machine.lab.id
  lun                = 1
  caching            = "ReadOnly"
}
