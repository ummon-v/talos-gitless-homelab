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

variable "metallb_version" {
  type        = string
  description = "MetalLB Helm chart version to deploy"
  default     = "0.15.3"
}

variable "metallb_address_pool" {
  type        = string
  description = "IP address range for MetalLB"
  default     = "192.168.1.202-192.168.1.209"
}

variable "externaldns_version" {
  type        = string
  description = "ExternalDNS Helm chart version to deploy"
  default     = "1.15.2"
}

variable "longhorn_version" {
  type        = string
  description = "Longhorn version to deploy"
  default     = "v1.11.1"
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
