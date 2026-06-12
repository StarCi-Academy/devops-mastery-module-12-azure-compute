# outputs.tf — values printed after apply (read with `terraform output`).
output "resource_group_name" {
  description = "Name of the Resource Group that scopes every resource in this lab."
  value       = azurerm_resource_group.lab.name
}

output "lb_public_ip" {
  description = "Public IPv4 of the Load Balancer — the single stable entry point in front of the elastic fleet."
  value       = azurerm_public_ip.lb.ip_address
}

output "vmss_name" {
  description = "Name of the Linux Virtual Machine Scale Set (use with `az vmss list-instances`)."
  value       = azurerm_linux_virtual_machine_scale_set.lab.name
}

output "vmss_instances" {
  description = "Initial instance count of the Scale Set (autoscale overrides this between min and max once active)."
  value       = azurerm_linux_virtual_machine_scale_set.lab.instances
}

output "vmss_identity_principal_id" {
  description = "Object ID of the Scale Set's System-Assigned Managed Identity (grant it RBAC roles by this ID)."
  value       = azurerm_linux_virtual_machine_scale_set.lab.identity[0].principal_id
}

output "autoscale_min_max" {
  description = "Autoscale capacity floor and ceiling enforced on the Scale Set."
  value = {
    minimum = var.min_instances
    maximum = var.max_instances
  }
}
