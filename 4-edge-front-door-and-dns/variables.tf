# variables.tf — parameterise subscription, location, the DNS zone name, the
# origin IP the A record points at, and the Front Door SKU.
variable "subscription_id" {
  description = "Azure Subscription ID the provider operates in. The provider authenticates against exactly one subscription; resources live in a Resource Group inside it."
  type        = string
}

variable "location" {
  description = "Azure region the Resource Group (and any regional resource) is created in. DNS and Front Door are global, but the RG still has a location."
  type        = string
  default     = "southeastasia"
}

variable "dns_zone_name" {
  description = "The public DNS zone name (a domain you own, e.g. lab.example.com). The 'www' A record is created inside this zone. You must delegate this domain's NS records to Azure for public resolution to work."
  type        = string
  default     = "lab.starci-academy.example"
}

variable "origin_ip" {
  description = "The IPv4 address the 'www' A record resolves to (e.g. the public IP of a VM or load balancer from an earlier lesson)."
  type        = string
  default     = "20.0.0.1"
}

variable "record_ttl" {
  description = "Time To Live (seconds) for the A record. Lower = faster propagation on change, higher = fewer resolver lookups. 300 is a common lab value."
  type        = number
  default     = 300
}

variable "frontdoor_sku" {
  description = "Front Door profile SKU. Standard_AzureFrontDoor covers CDN caching + routing; Premium_AzureFrontDoor adds WAF/Private Link. Standard is the cheap lab choice."
  type        = string
  default     = "Standard_AzureFrontDoor"
}

variable "lesson" {
  description = "Lesson slug written into the lesson tag so a cleanup script can filter exactly these resources."
  type        = string
  default     = "4-edge-front-door-and-dns"
}
