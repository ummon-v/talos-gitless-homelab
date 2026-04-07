CLUSTER_NAME := local-talos
TALOS_VERSION := v1.12.5
KUBERNETES_VERSION := 1.35.2
NODE_IP := 192.168.1.201
ENDPOINT := https://$(NODE_IP):6443

TALOSCONFIG := clusterconfig/talosconfig
TALOSCTL_FLAGS := --nodes $(NODE_IP) --endpoints $(NODE_IP) --talosconfig $(TALOSCONFIG)

.PHONY: generate-secrets generate-config apply bootstrap kubeconfig health dashboard reset clean

generate-secrets:
	talosctl gen secrets -o secrets.yaml

generate-config: secrets.yaml
	mkdir -p clusterconfig
	talosctl gen config $(CLUSTER_NAME) $(ENDPOINT) \
		--with-secrets secrets.yaml \
		--kubernetes-version $(KUBERNETES_VERSION) \
		--talos-version $(TALOS_VERSION) \
		--with-examples=false \
		--with-docs=false \
		--config-patch-control-plane @patches/allow-scheduling-on-cp.yaml \
		--config-patch @patches/install-disk.yaml \
		--config-patch @patches/network.yaml \
		--config-patch @patches/amd-gpu.yaml \
		--config-patch @patches/cluster-settings.yaml \
		--config-patch @patches/hostname.yaml \
		--config-patch @patches/longhorn.yaml \
		--config-patch @patches/kubelet.yaml \
		--output clusterconfig \
		--force

apply:
	talosctl apply-config --nodes $(NODE_IP) --file clusterconfig/controlplane.yaml

bootstrap:
	talosctl bootstrap $(TALOSCTL_FLAGS)

kubeconfig:
	talosctl kubeconfig $(TALOSCTL_FLAGS) -f kubeconfig

health:
	talosctl health $(TALOSCTL_FLAGS)

dashboard:
	talosctl dashboard $(TALOSCTL_FLAGS)

reset:
	talosctl reset $(TALOSCTL_FLAGS) --graceful
