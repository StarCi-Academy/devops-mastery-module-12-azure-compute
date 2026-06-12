# outputs.tf — values printed after apply (read with `terraform output`).
output "resource_group_name" {
  description = "Name of the Resource Group that scopes every resource in this lab."
  value       = azurerm_resource_group.lab.name
}

output "vm_public_ip" {
  description = "Public IPv4 of the Linux VM — SSH here to format/mount the data disk."
  value       = azurerm_public_ip.lab.ip_address
}

output "data_disk_id" {
  description = "Resource ID of the standalone Premium data disk attached at LUN 0."
  value       = azurerm_managed_disk.data.id
}

output "data_disk_tier" {
  description = "Storage account type (tier) of the data managed disk."
  value       = azurerm_managed_disk.data.storage_account_type
}

output "snapshot_id" {
  description = "Resource ID of the incremental snapshot taken of the data disk."
  value       = azurerm_snapshot.data.id
}

output "restored_disk_id" {
  description = "Resource ID of the disk restored from the snapshot and attached at LUN 1."
  value       = azurerm_managed_disk.restored.id
}
