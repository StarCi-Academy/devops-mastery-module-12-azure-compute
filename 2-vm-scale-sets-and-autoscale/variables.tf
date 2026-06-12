# variables.tf — parameterise subscription, location, Scale Set sizing and admin inputs.
variable "subscription_id" {
  description = "Azure Subscription ID the provider operates in. The provider authenticates against exactly one subscription; resources live in a Resource Group inside it."
  type        = string
}

variable "location" {
  description = "Azure region all resources are created in (e.g. southeastasia, eastus)."
  type        = string
  default     = "southeastasia"
}

variable "vm_sku" {
  description = "Per-instance VM SKU for the Scale Set. Standard_B1s is a low-cost burstable shape eligible for the 12-month free allowance (750 hours/month, shared across instances)."
  type        = string
  default     = "Standard_B1s"
}

variable "instances" {
  description = "Initial number of instances in the Scale Set. Autoscale overrides this between min and max once the setting is active."
  type        = number
  default     = 2
}

variable "min_instances" {
  description = "Autoscale floor — the Scale Set never drops below this instance count."
  type        = number
  default     = 2
}

variable "max_instances" {
  description = "Autoscale ceiling — the Scale Set never grows above this instance count (cost guardrail)."
  type        = number
  default     = 5
}

variable "admin_username" {
  description = "Local administrator username on each Scale Set instance. Must NOT be a reserved name like 'admin' or 'administrator' on Azure."
  type        = string
  default     = "azureadmin"
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key file used to authenticate each instance (key-based, password disabled). Generate with ssh-keygen -t ed25519."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "lesson" {
  description = "Lesson slug written into the lesson tag so a cleanup script can filter exactly these resources."
  type        = string
  default     = "2-vm-scale-sets-and-autoscale"
}
