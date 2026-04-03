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

resource "helm_release" "flux_operator" {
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

resource "kubernetes_namespace_v1" "cert_manager" {
  depends_on = [kubectl_manifest.longhorn]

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

resource "kubectl_manifest" "certmanager_clusterissuer_resourceset" {
  depends_on = [kubectl_manifest.certmanager_resourceset]

  wait      = true
  yaml_body = file("${path.module}/kubernetes/certmanager-clusterissuer-resourceset.yaml")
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
