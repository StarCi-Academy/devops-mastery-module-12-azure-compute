# variables.tf — parameterise subscription, location, VM size and admin inputs.
variable "subscription_id" {
  description = "Azure Subscription ID the provider operates in. The provider authenticates against exactly one subscription; resources live in a Resource Group inside it."
  type        = string
}

variable "location" {
  description = "Azure region all resources are created in (e.g. southeastasia, eastus)."
  type        = string
  default     = "southeastasia"
}

variable "vm_size" {
  description = "VM SKU (size). Standard_B1s is a low-cost burstable shape eligible for the 12-month free allowance (750 hours/month)."
  type        = string
  default     = "Standard_B1s"
}

variable "admin_username" {
  description = "Local administrator username for both VMs. Must NOT be a reserved name like 'admin' or 'administrator' on Azure."
  type        = string
  default     = "azureadmin"
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key file used to authenticate the Linux VM (key-based, password disabled). Generate with ssh-keygen -t ed25519."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "windows_admin_password" {
  description = "Password for the Windows VM local administrator. Azure enforces complexity: 12-123 chars, 3 of {lower, upper, digit, special}. Pass via TF_VAR_windows_admin_password, NEVER commit it."
  type        = string
  sensitive   = true
  default     = null
}

variable "lesson" {
  description = "Lesson slug written into the lesson tag so a cleanup script can filter exactly these resources."
  type        = string
  default     = "0-linux-and-windows-virtual-machines"
}
