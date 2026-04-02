variable "kubeconfig_path" {
  type        = string
  description = "Path to the kubeconfig file"
  default     = "~/.kube/config"
}

variable "kubeconfig_context" {
  type        = string
  description = "Kubernetes context to use"
  default     = "kind-kind"
}

variable "basedomain" {
  type        = string
  description = "Base domain for ingress resources"
  default     = "internal.local"
}

variable "pihole_password" {
  type        = string
  description = "Pi-hole admin password"
  sensitive   = true
}
