# outputs.tf — values printed after apply (read with `terraform output`).
output "resource_group_name" {
  description = "Name of the Resource Group that scopes every resource in this lab."
  value       = azurerm_resource_group.lab.name
}

output "linux_public_ip" {
  description = "Public IPv4 of the Linux VM — SSH here with the matching private key."
  value       = azurerm_public_ip.linux.ip_address
}

output "windows_public_ip" {
  description = "Public IPv4 of the Windows VM — RDP here with the admin password."
  value       = azurerm_public_ip.windows.ip_address
}

output "linux_vm_identity_principal_id" {
  description = "Object ID of the Linux VM's System-Assigned Managed Identity (grant it RBAC roles by this ID)."
  value       = azurerm_linux_virtual_machine.lab.identity[0].principal_id
}

output "linux_os_disk_type" {
  description = "Storage account type backing the Linux VM OS managed disk."
  value       = azurerm_linux_virtual_machine.lab.os_disk[0].storage_account_type
}
