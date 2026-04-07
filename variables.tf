variable "kubeconfig_path" {
  type        = string
  description = "Path to the kubeconfig file"
  default     = "~/.kube/config"
}

variable "kubeconfig_context" {
  type        = string
  description = "Kubernetes context to use"
  default     = "admin@local-talos"
}

variable "basedomain" {
  type        = string
  description = "Base domain for ingress resources"
  default     = "ummon.org"
}

variable "metallb_address_pool" {
  type        = string
  description = "IP address range for MetalLB"
  default     = "192.168.1.202-192.168.1.209"
}

variable "pihole_password" {
  type        = string
  description = "Pi-hole admin password"
  sensitive   = true
}

variable "cloudflare_api_token" {
  type        = string
  description = "Cloudflare API token for DNS-01 ACME challenge"
  sensitive   = true
}

variable "acme_email" {
  type        = string
  description = "Email address for Let's Encrypt ACME registration"
  default     = "ummon@ummon.org"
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
