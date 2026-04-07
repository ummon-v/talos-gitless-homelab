# Talos Gitless Kubernetes Homelab

Single-node Talos Linux Kubernetes cluster running on a **NiPoGi Pinova P1** mini PC (AMD Ryzen 3 3300U, 4C/4T up to 3.5 GHz, Radeon Vega Graphics, 16 GB DDR4, 1 TB SSD, WiFi 5, Bluetooth 4.2) deployed as a bare-metal homeserver on the local network.

The setup is split into two phases:

1. **Talos Setup** (`talos-setup/`) — bootstrap a single-node Talos Linux cluster on the hardware
2. **Kubernetes Platform** (`gitless-kubernetes-setup/`) — deploy and manage the Kubernetes platform and applications via Terraform

---

## Phase 1 — Talos Setup

### Prerequisites

- [talosctl](https://www.talos.dev/v1.12/introduction/getting-started/) installed
- Target node booted with the Talos ISO (see [Talos Image](#talos-image) below)
- Network connectivity to the node

### Talos Image

This setup uses a pre-built Talos secure boot image with AMD GPU support (extensions: `siderolabs/amdgpu`, `siderolabs/amd-ucode`):

```
factory.talos.dev/metal-installer-secureboot/d9e6af8fc736b04dfea44526fd180fdc60c8d09916049561800518ae4d11fd7f:v1.12.5
```

Download the ISO from [factory.talos.dev](https://factory.talos.dev) using the schematic ID above.

### Configuration

Before deploying, customize these files for your environment:

| File | What to change |
|------|---------------|
| `Makefile` | `NODE_IP` — set to your node's IP address |
| `patches/network.yaml` | Interface name, IP address, gateway, DNS servers |
| `patches/install-disk.yaml` | Disk path if different from `/dev/nvme0n1` |

### Deployment

```bash
# 1. Generate secrets (one-time, back up secrets.yaml securely)
make generate-secrets

# 2. Generate machine configs
make generate-config

# 3. Boot the node with the Talos ISO, then apply config
make apply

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

# Clean local generated files
make clean
```

### Updating Configuration

To change patches and re-apply:

1. Edit the relevant file in `patches/`
2. Run `make generate-config` (secrets are preserved)
3. Run `make apply`

---

## Phase 2 — Kubernetes Platform

Once the Talos cluster is running and `kubeconfig` is available, use the `gitless-kubernetes-setup/` directory to deploy the full Kubernetes platform via Terraform.

### Managed Components

- **Flux** — GitOps operator
- **Cert Manager** — TLS certificate management
- **Traefik** — Ingress controller
- **MetalLB** — Bare-metal load balancer
- **External DNS** — Dynamic DNS management
- **Longhorn** — Distributed block storage
- **Prometheus, Grafana, Loki, Alloy** — Observability stack
- **Pi-hole** — DNS-level ad blocking
- **Jellyfin** — Media server
- **EVCC** — EV charging controller
- **AMD GPU** — GPU workload support

---

## File Structure

```
├── talos-setup/
│   ├── Makefile                          # Automation targets
│   ├── patches/
│   │   ├── allow-scheduling-on-cp.yaml   # Enable workloads on control plane
│   │   ├── install-disk.yaml             # NVMe disk target
│   │   ├── network.yaml                  # Static IP, DNS, NTP
│   │   ├── amd-gpu.yaml                  # AMD GPU kernel module + installer image
│   │   └── cluster-settings.yaml         # CNI, subnets, discovery
│   ├── schematic/
│   │   └── schematic.yaml                # Image Factory extensions definition
│   ├── clusterconfig/                    # Generated (gitignored)
│   └── secrets.yaml                      # Generated (gitignored, back up offline)
│
├── gitless-kubernetes-setup/
│   ├── main.tf                           # Terraform configuration
│   ├── versions.tf                       # Provider versions
│   ├── variables.tf                      # Input variables
│   └── kubernetes/                       # Resource sets for all managed components
```

## Security

- `secrets.yaml` contains cluster PKI material — **back it up securely offline, never commit it**
- `clusterconfig/` and `kubeconfig` are gitignored
- Regenerating configs with `make generate-config` preserves cluster identity via `--with-secrets`
