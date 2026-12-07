provider "kubernetes" {
  config_path    = var.kubeconfig_path
  config_context = var.kubeconfig_context
}

provider "helm" {
  kubernetes = {
    config_path    = var.kubeconfig_path
    config_context = var.kubeconfig_context
  }
}

provider "kubectl" {
  config_path    = var.kubeconfig_path
  config_context = var.kubeconfig_context
}

# --- Flux ---

resource "helm_release" "flux_operator" {
  name             = "flux-operator"
  namespace        = "flux-system"
  repository       = "oci://ghcr.io/controlplaneio-fluxcd/charts"
  chart            = "flux-operator"
  version          = "0.60.0"
  create_namespace = true
  wait             = true
}

resource "helm_release" "flux_instance" {
  depends_on = [helm_release.flux_operator]

  name       = "flux"
  namespace  = "flux-system"
  repository = "oci://ghcr.io/controlplaneio-fluxcd/charts"
  chart      = "flux-instance"
  version    = "0.60.0"
  wait       = true

  values = [
    file("kubernetes/flux-components.yaml")
  ]
}

resource "kubectl_manifest" "flux_web" {
  depends_on = [helm_release.flux_instance]

  yaml_body = templatefile("${path.module}/kubernetes/flux-resourceset.yaml", {
    basedomain = var.basedomain
  })
}

# --- MetalLB ---

resource "kubernetes_namespace_v1" "metallb_system" {
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "metallb-system"
    labels = {
      "pod-security.kubernetes.io/enforce" = "privileged"
      "pod-security.kubernetes.io/audit"   = "privileged"
      "pod-security.kubernetes.io/warn"    = "privileged"
    }
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "metallb_resourceset" {
  depends_on = [kubernetes_namespace_v1.metallb_system]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/metallb-resourceset.yaml")
}

resource "kubectl_manifest" "metallb_config_resourceset" {
  depends_on = [kubernetes_namespace_v1.metallb_system]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/metallb-config-resourceset.yaml", {
    metallb_address_pool = var.metallb_address_pool
  })
}

# --- Cert-Manager ---

resource "kubernetes_namespace_v1" "cert_manager" {
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "cert-manager"
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "certmanager_resourcesetinputprovider" {
  depends_on = [kubernetes_namespace_v1.cert_manager]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/certmanager-resourcesetinputprovider.yaml")
}

resource "kubectl_manifest" "certmanager_resourceset" {
  depends_on = [kubectl_manifest.certmanager_resourcesetinputprovider]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/certmanager-resourceset.yaml")
}

resource "kubernetes_secret_v1" "hetzner_dns_api_token" {
  depends_on = [kubectl_manifest.certmanager_resourceset]

  metadata {
    name      = "hetzner-dns-api-token-secret"
    namespace = "cert-manager"
  }

  data = {
    token = var.hetzner_dns_api_token
  }

  type = "Opaque"
}

resource "kubectl_manifest" "certmanager_webhook_hetzner_resourceset" {
  depends_on = [kubectl_manifest.certmanager_resourceset]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/certmanager-webhook-hetzner-resourceset.yaml")
}

resource "kubectl_manifest" "certmanager_clusterissuer_resourceset" {
  depends_on = [
    kubernetes_secret_v1.hetzner_dns_api_token,
    kubectl_manifest.certmanager_webhook_hetzner_resourceset,
  ]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/certmanager-clusterissuer-resourceset.yaml", {
    acme_email = var.acme_email
  })
}

resource "kubectl_manifest" "reflector_resourceset" {
  depends_on = [kubectl_manifest.certmanager_resourceset]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/reflector-resourceset.yaml")
}

resource "kubectl_manifest" "wildcard_certificate_resourceset" {
  depends_on = [
    kubectl_manifest.certmanager_clusterissuer_resourceset,
    kubectl_manifest.reflector_resourceset,
  ]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/wildcard-certificate-resourceset.yaml", {
    basedomain = var.basedomain
  })
}

# --- External DNS ---

resource "kubernetes_namespace_v1" "external_dns" {
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "external-dns"
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubernetes_secret_v1" "hetzner_dns_api_token_externaldns" {
  depends_on = [kubernetes_namespace_v1.external_dns]

  metadata {
    name      = "hetzner-dns-api-token-secret"
    namespace = "external-dns"
  }

  data = {
    token = var.hetzner_dns_api_token
  }

  type = "Opaque"
}

resource "kubectl_manifest" "externaldns_webhookimage_resourcesetinputprovider" {
  depends_on = [kubernetes_namespace_v1.external_dns]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/externaldns-webhookimage-resourcesetinputprovider.yaml")
}

resource "kubectl_manifest" "externaldns_resourceset" {
  depends_on = [
    kubernetes_secret_v1.hetzner_dns_api_token_externaldns,
    kubectl_manifest.externaldns_webhookimage_resourcesetinputprovider,
  ]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/externaldns-resourceset.yaml", {
    basedomain = var.basedomain
  })
}

# --- Traefik ---

resource "kubernetes_namespace_v1" "traefik" {
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "traefik"
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "traefik_resourcesetinputprovider" {
  depends_on = [kubernetes_namespace_v1.traefik]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/traefik-resourcesetinputprovider.yaml")
}

resource "kubectl_manifest" "traefik_resourceset" {
  depends_on = [kubectl_manifest.traefik_resourcesetinputprovider]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/traefik-resourceset.yaml", {
    traefik_load_balancer_ip = var.traefik_load_balancer_ip
  })
}

# --- Longhorn ---

resource "kubernetes_namespace_v1" "longhorn_system" {
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "longhorn-system"
    labels = {
      "pod-security.kubernetes.io/enforce" = "privileged"
      "pod-security.kubernetes.io/audit"   = "privileged"
      "pod-security.kubernetes.io/warn"    = "privileged"
    }
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "longhorn_resourceset" {
  depends_on = [kubernetes_namespace_v1.longhorn_system]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/longhorn-resourceset.yaml")
}

# --- AMD GPU Device Plugin ---

resource "kubectl_manifest" "amd_gpu_resourceset" {
  depends_on = [helm_release.flux_instance]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/amd-gpu-resourceset.yaml")
}

# --- Pi-hole ---

resource "kubernetes_namespace_v1" "pihole" {
  count      = var.enable_pihole ? 1 : 0
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "pihole"
    labels = {
      "pod-security.kubernetes.io/enforce" = "privileged"
      "pod-security.kubernetes.io/audit"   = "privileged"
      "pod-security.kubernetes.io/warn"    = "privileged"
    }
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "pihole_resourcesetinputprovider" {
  count      = var.enable_pihole ? 1 : 0
  depends_on = [kubernetes_namespace_v1.pihole]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/pihole-resourcesetinputprovider.yaml")
}

resource "kubectl_manifest" "pihole_resourceset" {
  count      = var.enable_pihole ? 1 : 0
  depends_on = [kubectl_manifest.pihole_resourcesetinputprovider]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/pihole-resourceset.yaml", {
    basedomain                  = var.basedomain
    pihole_password             = var.pihole_password
    pihole_load_balancer_ip     = var.pihole_load_balancer_ip
    pihole_unbound_extra_config = var.pihole_unbound_extra_config
  })
}

# --- Jellyfin ---

resource "kubernetes_namespace_v1" "jellyfin" {
  count      = var.enable_jellyfin ? 1 : 0
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "jellyfin"
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "jellyfin_resourceset" {
  count      = var.enable_jellyfin ? 1 : 0
  depends_on = [kubernetes_namespace_v1.jellyfin]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/jellyfin-resourceset.yaml", {
    basedomain = var.basedomain
  })
}

# --- EVCC ---

resource "kubernetes_namespace_v1" "evcc" {
  count      = var.enable_evcc ? 1 : 0
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "evcc"
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "evcc_resourcesetinputprovider" {
  count      = var.enable_evcc ? 1 : 0
  depends_on = [kubernetes_namespace_v1.evcc]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/evcc-resourcesetinputprovider.yaml")
}

resource "kubectl_manifest" "evcc_resourceset" {
  count      = var.enable_evcc ? 1 : 0
  depends_on = [kubectl_manifest.evcc_resourcesetinputprovider]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/evcc-resourceset.yaml", {
    basedomain            = var.basedomain
    evcc_config           = var.evcc_config
    evcc_load_balancer_ip = var.evcc_load_balancer_ip
  })
}

# --- SearXNG ---

resource "kubernetes_namespace_v1" "searxng" {
  count      = var.enable_searxng ? 1 : 0
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "searxng"
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "searxng_resourceset" {
  count      = var.enable_searxng ? 1 : 0
  depends_on = [kubernetes_namespace_v1.searxng]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/searxng-resourceset.yaml", {
    searxng_url        = var.searxng_url
    searxng_host       = regex("^(?:https?://)?([^/]+)", var.searxng_url)[0]
    searxng_secret_key = var.searxng_secret_key
  })
}

# --- Home Assistant ---

resource "kubernetes_namespace_v1" "homeassistant" {
  count      = var.enable_homeassistant ? 1 : 0
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "homeassistant"
    # hostNetwork for mDNS discovery violates baseline PSA, which Talos enforces by default.
    labels = {
      "pod-security.kubernetes.io/enforce" = "privileged"
      "pod-security.kubernetes.io/audit"   = "privileged"
      "pod-security.kubernetes.io/warn"    = "privileged"
    }
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "homeassistant_resourceset" {
  count      = var.enable_homeassistant ? 1 : 0
  depends_on = [kubernetes_namespace_v1.homeassistant]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/homeassistant-resourceset.yaml", {
    basedomain = var.basedomain
  })
}

# --- Observability ---

resource "kubernetes_namespace_v1" "observability" {
  depends_on = [helm_release.flux_instance]

  metadata {
    name = "observability"
    labels = {
      "pod-security.kubernetes.io/enforce" = "privileged"
      "pod-security.kubernetes.io/audit"   = "privileged"
      "pod-security.kubernetes.io/warn"    = "privileged"
    }
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "loki_resourceset" {
  depends_on = [kubernetes_namespace_v1.observability]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/loki-resourceset.yaml")
}

resource "kubectl_manifest" "alloy_resourceset" {
  depends_on = [kubectl_manifest.loki_resourceset]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/alloy-resourceset.yaml")
}

resource "kubectl_manifest" "radeon_exporter_resourceset" {
  depends_on = [kubernetes_namespace_v1.observability]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/radeon-exporter-resourceset.yaml")
}

resource "kubectl_manifest" "prometheus_resourceset" {
  depends_on = [kubernetes_namespace_v1.observability]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/prometheus-resourceset.yaml")
}

resource "kubectl_manifest" "grafana_resourceset" {
  depends_on = [
    kubectl_manifest.loki_resourceset,
    kubectl_manifest.prometheus_resourceset
  ]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/grafana-resourceset.yaml", {
    basedomain       = var.basedomain
    grafana_password = var.grafana_password
  })
}
