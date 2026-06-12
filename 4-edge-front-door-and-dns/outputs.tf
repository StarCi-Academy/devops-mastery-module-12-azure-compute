# outputs.tf — values printed after apply (read with `terraform output`).
output "resource_group_name" {
  description = "Name of the Resource Group that scopes every resource in this lab."
  value       = azurerm_resource_group.lab.name
}

output "dns_zone_name" {
  description = "The public DNS zone name."
  value       = azurerm_dns_zone.lab.name
}

output "dns_name_servers" {
  description = "The four Azure anycast name servers for the zone — delegate the parent domain to these for public resolution."
  value       = azurerm_dns_zone.lab.name_servers
}

output "www_record_fqdn" {
  description = "The fully qualified domain name of the www A record (e.g. www.lab.example.com)."
  value       = azurerm_dns_a_record.www.fqdn
}

output "frontdoor_endpoint_host_name" {
  description = "The anycast host name of the Front Door endpoint (e.g. starci-edge-xxxx.z01.azurefd.net) — the global edge entry point."
  value       = azurerm_cdn_frontdoor_endpoint.lab.host_name
}
