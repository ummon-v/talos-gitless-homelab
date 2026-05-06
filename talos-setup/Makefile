CLUSTER_NAME := local-talos
TALOS_VERSION := v1.13.0
KUBERNETES_VERSION := 1.36.0
SCHEMATIC_ID := 7c9e329e408b058e4bdb5e18e4af75eed95d5b53944d6024fa59f8fa235e1741
INSTALLER_IMAGE := factory.talos.dev/metal-installer/$(SCHEMATIC_ID):$(TALOS_VERSION)
NODE_IP := 192.168.1.201
NODE_PREFIX := 24
GATEWAY := 192.168.1.1
ENDPOINT := https://$(NODE_IP):6443

TALOSCONFIG := clusterconfig/talosconfig
TALOSCTL_FLAGS := --nodes $(NODE_IP) --endpoints $(NODE_IP) --talosconfig $(TALOSCONFIG)

.PHONY: generate-secrets generate-config apply bootstrap kubeconfig health dashboard upgrade-talos upgrade-k8s reset clean

generate-secrets:
	talosctl gen secrets -o secrets.yaml

generate-config: secrets.yaml
	mkdir -p clusterconfig
	sed 's|__INSTALLER_IMAGE__|$(INSTALLER_IMAGE)|g' patches/install-disk.yaml > clusterconfig/install-disk.yaml
	sed -e 's|__NODE_IP__|$(NODE_IP)|g' -e 's|__NODE_PREFIX__|$(NODE_PREFIX)|g' -e 's|__GATEWAY__|$(GATEWAY)|g' patches/network.yaml > clusterconfig/network.yaml
	talosctl gen config $(CLUSTER_NAME) $(ENDPOINT) \
		--with-secrets secrets.yaml \
		--kubernetes-version $(KUBERNETES_VERSION) \
		--talos-version $(TALOS_VERSION) \
		--with-examples=false \
		--with-docs=false \
		--config-patch-control-plane @patches/allow-scheduling-on-cp.yaml \
		--config-patch @clusterconfig/install-disk.yaml \
		--config-patch @clusterconfig/network.yaml \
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

upgrade-talos:
	talosctl upgrade $(TALOSCTL_FLAGS) --image $(INSTALLER_IMAGE)

upgrade-k8s:
	talosctl upgrade-k8s $(TALOSCTL_FLAGS) --to $(KUBERNETES_VERSION)

reset:
	talosctl reset $(TALOSCTL_FLAGS) --graceful
