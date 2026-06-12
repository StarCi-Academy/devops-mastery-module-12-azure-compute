# variables.tf — parameterise subscription, location, VM size and disk inputs.
variable "subscription_id" {
  description = "Azure Subscription ID the provider operates in. The provider authenticates against exactly one subscription; resources live in a Resource Group inside it."
  type        = string
}

variable "location" {
  description = "Azure region all resources are created in (e.g. southeastasia, eastus). Must support availability zones for zonal Premium/Ultra disks."
  type        = string
  default     = "southeastasia"
}

variable "zone" {
  description = "Availability Zone the VM and zonal managed disks are pinned to. A disk and the VM it attaches to MUST be in the same zone."
  type        = string
  default     = "1"
}

variable "vm_size" {
  description = "VM SKU (size). Standard_B2s is a low-cost burstable shape that supports Premium SSD data disks (Standard_B1s does not in every region)."
  type        = string
  default     = "Standard_B2s"
}

variable "admin_username" {
  description = "Local administrator username for the Linux VM. Must NOT be a reserved name like 'admin' or 'administrator' on Azure."
  type        = string
  default     = "azureadmin"
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key file used to authenticate the Linux VM (key-based, password disabled). Generate with ssh-keygen -t ed25519."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "data_disk_size_gb" {
  description = "Size in GB of the empty Premium data disk created and attached to the VM. The restored-from-snapshot disk must be >= this size."
  type        = number
  default     = 32
}

variable "data_disk_storage_account_type" {
  description = "Managed-disk tier of the data disk. Premium_LRS = high-IOPS SSD for production; Standard_LRS = cheap HDD; StandardSSD_LRS = balanced; UltraSSD_LRS = provisioned IOPS (needs zone + iops/mbps)."
  type        = string
  default     = "Premium_LRS"
}

variable "lesson" {
  description = "Lesson slug written into the lesson tag so a cleanup script can filter exactly these resources."
  type        = string
  default     = "1-managed-disks-for-vms"
}
