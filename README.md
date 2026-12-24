# Talos Gitless Kubernetes Homelab

Single-node Talos Linux Kubernetes cluster running on a **NiPoGi Pinova P1** mini PC (AMD Ryzen 3 3300U, 4C/4T up to 3.5 GHz, Radeon Vega Graphics, 16 GB DDR4, 1 TB SSD, WiFi 5, Bluetooth 4.2) deployed as a bare-metal homeserver on the local network.

The setup is split into two phases:

1. **Talos Setup** (`talos-setup/`) — bootstrap a single-node Talos Linux cluster on the hardware
2. **Kubernetes Platform** (`gitless-kubernetes-setup/`) — deploy and manage the Kubernetes platform and applications via Terraform

---

## Phase 1 — Talos Setup

### Prerequisites

- [talosctl](https://www.talos.dev/v1.15/introduction/getting-started/) installed
- Network connectivity to the node

### Configuration

Cluster, node, and version settings live in `talos-setup/config.mk`. To override any value without modifying the committed file, create a gitignored `talos-setup/config.local.mk` containing only the variables you want to change:

```makefile
# talos-setup/config.local.mk
NODE_IP := 10.0.0.5
```

| Variable | Description |
|----------|-------------|
| `CLUSTER_NAME` | Talos cluster name |
| `TALOS_VERSION` | Talos OS version (also feeds `INSTALLER_IMAGE`) |
| `KUBERNETES_VERSION` | Kubernetes version baked into the generated config |
| `SCHEMATIC_ID` | Talos image factory schematic ID |
| `NODE_IP` | Node IP address |
| `NODE_PREFIX` | Node network prefix length |
| `GATEWAY` | Network gateway |

### Deployment

```bash
# 1. Generate secrets (one-time, back up secrets.yaml securely)
make generate-secrets

# 2. Generate machine configs
make generate-config

# 3. Boot the node with the Talos ISO, then apply config
#    (uses the maintenance-mode API; no talosconfig yet)
make apply-initial

# 4. Wait for the node to install and reboot, then bootstrap etcd
make bootstrap

# 5. Retrieve kubeconfig
make kubeconfig

# 6. Verify
kubectl --kubeconfig kubeconfig get nodes
```

### Day-2 Operations

```bash
# Check cluster health
make health

# Open Talos dashboard
make dashboard

# Reset node (destructive — wipes the node)
make reset
```

### Updating Configuration

To change patches and re-apply:

1. Edit the relevant file in `patches/`
2. Run `make generate-config` (secrets are preserved)
3. Run `make apply`

Since Talos 1.14 the patches use the multi-document config format (for example `LinkConfig`, `KubeletConfig`, `UnattendedInstallConfig`); the old v1alpha1 fields (`machine.install`, `machine.kubelet`, `machine.network.nameservers`, `cluster.network`, ...) are mutually exclusive with the new documents and must not be used in patches.

### Updating Talos or Kubernetes Version

Versions are pinned in `talos-setup/config.mk` (or override in `talos-setup/config.local.mk`):

- `TALOS_VERSION` — Talos OS version (also feeds `INSTALLER_IMAGE`)
- `KUBERNETES_VERSION` — Kubernetes version baked into the generated config

#### Upgrade Talos

```bash
# 1. Bump TALOS_VERSION in talos-setup/config.mk (or config.local.mk)
# 2. Regenerate machine configs so the new version is reflected
make generate-config

# 3. Upgrade the running node to the new installer image
#    (node installs the new image and reboots)
make upgrade-talos

# 4. Re-apply the regenerated config
make apply
```

#### Upgrade Kubernetes

```bash
# 1. Bump KUBERNETES_VERSION in talos-setup/config.mk (or config.local.mk)
# 2. Regenerate machine configs
make generate-config

# 3. Apply the regenerated config
make apply

# 4. Roll the Kubernetes control plane / kubelet to the new version
make upgrade-k8s
```

After either upgrade, verify with `make health` and `kubectl --kubeconfig kubeconfig get nodes`.

---

## Phase 2 — Kubernetes Platform

Once the Talos cluster is running and `kubeconfig` is available, use the `gitless-kubernetes-setup/` directory to deploy the full Kubernetes platform via Terraform.

### Managed Components

Always deployed:

- **Flux** — GitOps operator
- **Cert Manager** — TLS certificate management (issues a single `*.${basedomain}` wildcard certificate shared by every ingress)
- **Reflector** — Mirrors the wildcard TLS secret into every namespace that needs it
- **Traefik** — Ingress controller
- **MetalLB** — Bare-metal load balancer
- **External DNS** — Dynamic DNS management
- **Longhorn** — Distributed block storage (data path `/var/mnt/longhorn`, provisioned by the Talos `UserVolumeConfig` patch; Talos 1.14 workload isolation makes `/var/lib/longhorn` unreachable from pods)
- **Prometheus, Grafana, Loki, Alloy** — Observability stack
- **AMD GPU** — GPU workload support
- **Radeon Exporter** — Prometheus metrics for the AMD GPU

Optional (toggle via Terraform variables, all default `false`):

- **Pi-hole** — DNS-level ad blocking — `enable_pihole`
- **Jellyfin** — Media server — `enable_jellyfin`
- **EVCC** — EV charging controller — `enable_evcc`
- **SearXNG** — Privacy-focused metasearch engine — `enable_searxng` (URL via `searxng_url`, deployed with maximum-privacy settings: no autocomplete, image proxy, POST queries, HTML+JSON formats for MCP/API use, limiter disabled, no persistence)
- **Home Assistant** — Home automation hub — `enable_homeassistant` (no official Helm chart exists; deployed via the auto-updated community chart `pajikos/home-assistant-helm-chart`, which tracks the official `ghcr.io/home-assistant/home-assistant` image)

### TLS Certificates

A single wildcard certificate covers every ingress:

- Cert Manager issues `*.${basedomain}` (and the apex) via Let's Encrypt using the official Hetzner DNS-01 webhook solver (`hetzner/cert-manager-webhook-hetzner`, Hetzner Console / Cloud API), storing it in the `cert-manager/wildcard-tls` Secret. The zone must be managed in the Hetzner Console (`console.hetzner.com`) — the legacy DNS Console (`dns.hetzner.com`) is being shut down in May 2026.
- Reflector mirrors that Secret into every namespace via `reflector.v1.k8s.emberstack.com/reflection-auto-enabled` annotations.
- Each ingress simply references `secretName: wildcard-tls` — no per-service `Certificate` or `cert-manager.io/cluster-issuer` annotation is needed.

Adding a new service therefore costs no ACME order and no Let's Encrypt rate-limit budget.

### Configuration

Common Terraform variables (see `gitless-kubernetes-setup/variables.tf` for the full list):

| Variable | Description | Default |
|----------|-------------|---------|
| `basedomain` | Base domain for ingress resources | `domain.example` |
| `acme_email` | Email address for Let's Encrypt ACME registration | `mail@domain.example` |
| `metallb_address_pool` | IP range advertised by MetalLB | `192.168.0.3-192.168.0.10` |
| `traefik_load_balancer_ip` | Load balancer IP for Traefik ingress | `192.168.0.3` |
| `pihole_load_balancer_ip` | Load balancer IP for Pi-hole DNS | `192.168.0.4` |
| `evcc_load_balancer_ip` | Load balancer IP for EVCC | `192.168.0.5` |
| `enable_pihole` | Deploy Pi-hole | `false` |
| `pihole_unbound_extra_config` | Extra unbound configuration for Pi-hole | `""` |
| `enable_jellyfin` | Deploy Jellyfin | `false` |
| `enable_evcc` | Deploy EVCC | `false` |
| `enable_searxng` | Deploy SearXNG | `false` |
| `searxng_url` | Full URL where SearXNG is served | `https://searxng.domain.example` |
| `enable_homeassistant` | Deploy Home Assistant | `false` |

The `basedomain` and `acme_email` defaults are placeholders — override them via tfvars with your actual domain and email. Sensitive values (`pihole_password`, `hetzner_dns_api_token`, `evcc_config`, `grafana_password`, `searxng_secret_key`) must also be supplied via tfvars.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.
