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
