# outputs.tf — values printed after apply (read with `terraform output`).
output "resource_group_name" {
  description = "Name of the Resource Group that scopes every resource in this lab."
  value       = azurerm_resource_group.lab.name
}

output "l4_lb_public_ip" {
  description = "Public IPv4 of the L4 Load Balancer frontend — curl http://<ip> hits the TCP rule and round-robins over the backend pool."
  value       = azurerm_public_ip.lb.ip_address
}

output "l7_appgw_public_ip" {
  description = "Public IPv4 of the L7 Application Gateway frontend — curl http://<ip>/app/ vs http://<ip>/api/ to see path-based routing."
  value       = azurerm_public_ip.appgw.ip_address
}

output "l4_backend_pool_id" {
  description = "ID of the standalone L4 backend address pool (members attached via NIC association)."
  value       = azurerm_lb_backend_address_pool.l4.id
}

output "appgw_backend_pool_names" {
  description = "Names of the two App Gateway backend pools the URL path map splits traffic across."
  value       = [for p in azurerm_application_gateway.l7.backend_address_pool : p.name]
}
