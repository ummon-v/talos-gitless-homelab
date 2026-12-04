variable "kubeconfig_path" {
  type        = string
  description = "Path to the kubeconfig file"
  default     = "~/.kube/config"
}

variable "kubeconfig_context" {
  type        = string
  description = "Kubernetes context to use, written to cluster.auto.tfvars by talos-setup's make generate-config"
}

variable "basedomain" {
  type        = string
  description = "Base domain for ingress resources"
  default     = "domain.example"
}

variable "metallb_address_pool" {
  type        = string
  description = "IP address range for MetalLB"
  default     = "192.168.0.3-192.168.0.10"
}

variable "traefik_load_balancer_ip" {
  type        = string
  description = "Load balancer IP for Traefik ingress"
  default     = "192.168.0.3"
}

variable "pihole_load_balancer_ip" {
  type        = string
  description = "Load balancer IP for Pi-hole DNS service"
  default     = "192.168.0.4"
}

variable "evcc_load_balancer_ip" {
  type        = string
  description = "Load balancer IP for EVCC service"
  default     = "192.168.0.5"
}

variable "enable_jellyfin" {
  type        = bool
  description = "Whether to deploy Jellyfin"
  default     = false
}

variable "enable_evcc" {
  type        = bool
  description = "Whether to deploy EVCC"
  default     = false
}

variable "enable_pihole" {
  type        = bool
  description = "Whether to deploy Pi-hole"
  default     = false
}

variable "enable_searxng" {
  type        = bool
  description = "Whether to deploy SearXNG"
  default     = false
}

variable "enable_homeassistant" {
  type        = bool
  description = "Whether to deploy Home Assistant"
  default     = false
}

variable "searxng_url" {
  type        = string
  description = "Full URL where SearXNG is served, scheme and host only, no path or port (ingress host and base_url)"
  default     = "https://searxng.domain.example"
}

variable "searxng_secret_key" {
  type        = string
  description = "SearXNG secret key used for session and CSRF token signing"
  sensitive   = true
}

variable "pihole_password" {
  type        = string
  description = "Pi-hole admin password"
  sensitive   = true
}

variable "pihole_unbound_extra_config" {
  type        = string
  description = "Extra unbound configuration for Pi-hole"
  default     = ""
}

variable "hetzner_dns_api_token" {
  type        = string
  description = "Hetzner DNS API token used by cert-manager DNS-01 webhook and external-dns"
  sensitive   = true
}

variable "acme_email" {
  type        = string
  description = "Email address for Let's Encrypt ACME registration"
  default     = "mail@domain.example"
}

variable "evcc_config" {
  type        = string
  description = "Configuration for EVCC"
  sensitive   = true
}

variable "grafana_password" {
  type        = string
  description = "Grafana admin password"
  sensitive   = true
}
