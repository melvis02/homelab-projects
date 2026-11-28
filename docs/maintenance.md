# Homelab Maintenance Guide

This guide covers regular maintenance tasks for your Proxmox and Kubernetes homelab.

## Credentials & Secrets

### Rotating Secrets (SOPS + Age)
Your secrets are encrypted using Mozilla SOPS and Age. The private key is located at `age.agekey` in the root of the repository.

To edit an existing secret:
```bash
# Ensure environment is loaded (e.g., `direnv allow` or `source .envrc`)
sops infrastructure/path/to/secret.sops.yaml
```

To create a new secret:
```bash
# maintain the .sops.yaml rules
sops infrastructure/path/to/new-secret.sops.yaml
```

To rotate the Age key:
1. Generate a new key: `age-keygen -o new.agekey`
2. Update `.sops.yaml` with the new public key.
3. Re-encrypt all secrets:
   ```bash
   find . -name "*.sops.yaml" -exec sops --rotate --in-place --add-age <new_public_key> --rm-age <old_public_key> {} \;
   ```

## Updates

### Proxmox VE
1. SSH into the Proxmox host.
2. Run standard Debian updates:
   ```bash
   apt update
   apt dist-upgrade
   ```
3. Reboot if a kernel update was installed.

### Talos Kubernetes Nodes
Talos is immutable. Updates are applied via API using your Image Factory schematic (preserving `intel-ucode` and `i915-ucode` extensions).

1. **Backup**: Take an etcd snapshot from the control plane:
   ```bash
   export TALOSCONFIG=$(pwd)/proxmox-talos-tf/talosconfig
   talosctl -n 192.168.71.10 etcd snapshot ./etcd-snapshot.db
   ```
2. **Upgrade Talos OS (one node at a time)**:
   Get your current schematic URL from `proxmox-talos-tf/image.tf` (`tofu -chdir=proxmox-talos-tf output -raw gpu_installer_url`) and upgrade control plane → worker-1 → gpu-worker-0:
   ```bash
   IMAGE="factory.talos.dev/installer/a683c6815d2bc2730ebdede009776636f35f9b1b2f66fa8ca9e14f321bdda54d:<new-talos-version>"
   talosctl upgrade --nodes 192.168.71.10 --image "$IMAGE"
   talosctl upgrade --nodes 192.168.71.12 --image "$IMAGE"
   talosctl upgrade --nodes 192.168.71.102 --image "$IMAGE"
   ```
   > **Tip**: Wait for each node to come back `Ready` before moving to the next. If `talos-as5-6n5` (GPU worker) gets overloaded during `talos-6g4-tag`'s drain, let `talos-6g4-tag` finish first so stateless pods return to it before upgrading `192.168.71.102`.
3. **Upgrade Kubernetes**:
   ```bash
   talosctl --nodes 192.168.71.10 upgrade-k8s --to <new-k8s-version> --dry-run
   talosctl --nodes 192.168.71.10 upgrade-k8s --to <new-k8s-version>
   ```
4. **Update OpenTofu**: Update `talos_version`, `kubernetes_version`, and `talos_iso` in `proxmox-talos-tf/vars.tf` and commit.

### Kubernetes Workloads (Flux)
Most workloads are managed by Flux.

1. **Helm Charts**:
   - Check `repository.yaml` or `release.yaml` files for version pins.
   - Update the `version` field to the desired version.
   - If upgrading `intel-device-plugins-operator`, also bump `spec.image` in `infrastructure-configs/intel-gpu-device-plugin.yaml` to match.
   - Commit and push. Flux will apply the update.
   
2. **Flux Itself**:
   - Upgrade the Flux CLI locally: `brew upgrade fluxcd/tap/flux`
   - Re-export the Flux manifests (preserving the image-automation extra controllers) and commit/push:
     ```bash
     flux install --components-extra=image-reflector-controller,image-automation-controller --export > clusters/talos-homelab/flux-system/gotk-components.yaml
     ```

## Backup & Restore

### Kubernetes Resources
Ensure all your manifests are committed to git. This is your primary restoration source.

### Persistent Data
(Add details if Velero or other backup solutions are implemented)
- Currently, standard GitOps practices cover configuration.
- For PVCs, consider setting up VolumeSnapshots if your storage provider supports it.
