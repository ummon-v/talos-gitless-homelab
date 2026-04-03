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

resource "kubernetes_namespace_v1" "metallb_system" {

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

resource "helm_release" "metallb" {
  depends_on = [kubernetes_namespace_v1.metallb_system]

  name       = "metallb"
  namespace  = "metallb-system"
  repository = "https://metallb.github.io/metallb"
  chart      = "metallb"
  version    = var.metallb_version
  wait       = true

  values = [
    yamlencode({
      speaker = {
        ignoreExcludeLB = true
      }
    })
  ]
}

resource "kubectl_manifest" "metallb_ipaddresspool" {
  depends_on = [helm_release.metallb]

  yaml_body = templatefile("${path.module}/kubernetes/metallb-ipaddresspool.yaml", {
    metallb_address_pool = var.metallb_address_pool
  })
}

resource "kubectl_manifest" "metallb_l2advertisement" {
  depends_on = [kubectl_manifest.metallb_ipaddresspool]

  yaml_body = file("${path.module}/kubernetes/metallb-l2advertisement.yaml")
}

resource "helm_release" "flux_operator" {
  depends_on       = [kubectl_manifest.metallb_l2advertisement]
  name             = "flux-operator"
  namespace        = "flux-system"
  repository       = "oci://ghcr.io/controlplaneio-fluxcd/charts"
  chart            = "flux-operator"
  create_namespace = true
  wait             = true
}

resource "helm_release" "flux_instance" {
  depends_on = [helm_release.flux_operator]

  name       = "flux"
  namespace  = "flux-system"
  repository = "oci://ghcr.io/controlplaneio-fluxcd/charts"
  chart      = "flux-instance"
  wait       = true

  values = [
    file("kubernetes/flux-components.yaml")
  ]
}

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

data "http" "longhorn_manifest" {
  url = "https://raw.githubusercontent.com/longhorn/longhorn/${var.longhorn_version}/deploy/longhorn.yaml"
}

data "kubectl_file_documents" "longhorn" {
  content = data.http.longhorn_manifest.response_body
}

resource "kubectl_manifest" "longhorn" {
  depends_on = [kubernetes_namespace_v1.longhorn_system]

  for_each  = data.kubectl_file_documents.longhorn.manifests
  yaml_body = each.value

  wait = true
}

resource "kubernetes_namespace_v1" "external_dns" {
  depends_on = [kubectl_manifest.longhorn]

  metadata {
    name = "external-dns"
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubernetes_secret_v1" "cloudflare_api_token_externaldns" {
  depends_on = [kubernetes_namespace_v1.external_dns]

  metadata {
    name      = "cloudflare-api-token-secret"
    namespace = "external-dns"
  }

  data = {
    api-token = var.cloudflare_api_token
  }

  type = "Opaque"
}

resource "kubectl_manifest" "externaldns_resourcesetinputprovider" {
  depends_on = [kubernetes_secret_v1.cloudflare_api_token_externaldns]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/externaldns-resourcesetinputprovider.yaml")
}

resource "kubectl_manifest" "externaldns_resourceset" {
  depends_on = [kubectl_manifest.externaldns_resourcesetinputprovider]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/externaldns-resourceset.yaml", {
    basedomain = var.basedomain
  })
}

resource "kubernetes_namespace_v1" "cert_manager" {
  depends_on = [kubectl_manifest.externaldns_resourceset]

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

resource "kubernetes_secret_v1" "cloudflare_api_token" {
  depends_on = [kubectl_manifest.certmanager_resourceset]

  metadata {
    name      = "cloudflare-api-token-secret"
    namespace = "cert-manager"
  }

  data = {
    api-token = var.cloudflare_api_token
  }

  type = "Opaque"
}

resource "kubectl_manifest" "certmanager_clusterissuer_resourceset" {
  depends_on = [kubernetes_secret_v1.cloudflare_api_token]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/certmanager-clusterissuer-resourceset.yaml", {
    acme_email = var.acme_email
  })
}

resource "kubernetes_namespace_v1" "traefik" {
  depends_on = [kubectl_manifest.certmanager_clusterissuer_resourceset]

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

  wait      = true
  yaml_body = file("${path.module}/kubernetes/traefik-resourceset.yaml")
}

resource "kubectl_manifest" "flux_web" {
  depends_on = [kubectl_manifest.traefik_resourceset]

  yaml_body = templatefile("${path.module}/kubernetes/flux-web.yaml", {
    basedomain  = var.basedomain
    cert_issuer = "local-cert-issuer"
  })
}

resource "kubernetes_namespace_v1" "pihole" {
  depends_on = [kubectl_manifest.traefik_resourceset]

  metadata {
    name = "pihole"
  }

  lifecycle {
    ignore_changes = [metadata]
  }
}

resource "kubectl_manifest" "pihole_resourcesetinputprovider" {
  depends_on = [kubernetes_namespace_v1.pihole]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/pihole-resourcesetinputprovider.yaml")
}

resource "kubectl_manifest" "pihole_resourceset" {
  depends_on = [kubectl_manifest.pihole_resourcesetinputprovider]

  wait = true
  yaml_body = templatefile("${path.module}/kubernetes/pihole-resourceset.yaml", {
    basedomain      = var.basedomain
    pihole_password = var.pihole_password
    cert_issuer     = "local-cert-issuer"
  })
}
