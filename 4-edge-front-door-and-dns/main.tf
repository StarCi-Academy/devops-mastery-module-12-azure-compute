# main.tf — Edge capstone on Azure: a public DNS zone + an A record, plus an
# Azure Front Door profile + endpoint, terraform-first.
#
# Mental model: on Azure EVERY resource lives inside a Resource Group (RG) — the
# RG is the lifecycle + scope boundary (delete the RG, every child dies; RBAC
# role assignments and locks attach at the RG). DNS and Front Door are GLOBAL
# services (not bound to the RG's region), but they are still declared inside an
# RG like everything else. This lab wires the two halves of an edge front door:
#   1. azurerm_dns_zone + azurerm_dns_a_record — authoritative public DNS, so a
#      human-friendly name (www.<zone>) resolves to an origin IPv4.
#   2. azurerm_cdn_frontdoor_profile + azurerm_cdn_frontdoor_endpoint — Azure
#      Front Door Standard, the global edge/CDN entry point with an anycast
#      *.azurefd.net host name that terminates close to the user.
# `terraform fmt/validate/init` run offline; `plan/apply` need real Azure
# credentials AND a delegated domain (see .e2e/agnostic/*-require-creds.md).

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
# deletes every resource declared below, including the global DNS zone and Front
# Door profile (they are global services but still scoped to one RG).
resource "azurerm_resource_group" "lab" {
  name     = "starci-edge-lab-rg"
  location = var.location
  tags     = local.common_tags
}

# The public DNS zone — the authoritative source for var.dns_zone_name. Azure
# DNS is a GLOBAL service: its anycast name servers answer queries worldwide,
# but the zone resource still belongs to one RG. After apply, you must delegate
# the parent domain to the four NS records Azure assigns (output name_servers)
# for public resolution to work.
resource "azurerm_dns_zone" "lab" {
  name                = var.dns_zone_name
  resource_group_name = azurerm_resource_group.lab.name
  tags                = local.common_tags
}

# A DNS A record — maps the hostname "www.<zone>" to an IPv4 origin. The record
# lives INSIDE the zone above (zone_name + resource_group_name point at it). ttl
# controls how long resolvers cache the answer.
resource "azurerm_dns_a_record" "www" {
  name                = "www"
  zone_name           = azurerm_dns_zone.lab.name
  resource_group_name = azurerm_resource_group.lab.name
  ttl                 = var.record_ttl
  records             = [var.origin_ip]
  tags                = local.common_tags
}

# The Azure Front Door profile — the global edge/CDN platform. A profile is the
# top-level container; Standard_AzureFrontDoor gives caching + global routing,
# Premium adds WAF/Private Link. response_timeout_seconds bounds how long the
# edge waits on the origin. Front Door is global (no region argument).
resource "azurerm_cdn_frontdoor_profile" "lab" {
  name                     = "starci-edge-afd"
  resource_group_name      = azurerm_resource_group.lab.name
  sku_name                 = var.frontdoor_sku
  response_timeout_seconds = 120
  tags                     = local.common_tags
}

# The Front Door endpoint — the anycast entry point clients hit. Azure assigns a
# host name in the form "<name>-<hash>.<region>.azurefd.net"; that name resolves
# via anycast to the nearest edge PoP, terminating TLS close to the user before
# routing to the origin. The endpoint lives inside the profile via
# cdn_frontdoor_profile_id.
resource "azurerm_cdn_frontdoor_endpoint" "lab" {
  name                     = "starci-edge"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.lab.id
  enabled                  = true
  tags                     = local.common_tags
}
