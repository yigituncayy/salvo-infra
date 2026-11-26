# Runbook 02: Ubuntu 24.04 cloud-init template (VM 9000)

Golden image for all Linux guests. Every clone inherits its hardware baseline ([ADR-0006](../decisions/0006-vm-baseline.md)).

## 1. Image: download, verify, bake

```bash
cd /root
wget https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img
wget https://cloud-images.ubuntu.com/noble/current/SHA256SUMS
sha256sum -c SHA256SUMS --ignore-missing
sudo apt install -y libguestfs-tools
virt-customize -a noble-server-cloudimg-amd64.img --install qemu-guest-agent --timezone Europe/Istanbul
```

- The image is verified against Canonical's checksums before use.
- `qemu-guest-agent` is baked in offline: Terraform's create call waits for the agent to report the guest's addresses.
  (Packer replaces this step once image builds move into CI.)

## 2. Template

```bash
qm create 9000 --name ubuntu-2404-template --ostype l26 \
  --memory 2048 --cores 2 --cpu host \
  --net0 virtio,bridge=vmbr1 \
  --scsihw virtio-scsi-single --agent enabled=1 \
  --serial0 socket --vga serial0
qm set 9000 --scsi0 local-lvm:0,import-from=/root/noble-server-cloudimg-amd64.img,discard=on,ssd=1
qm set 9000 --ide2 local-lvm:cloudinit
qm set 9000 --boot order=scsi0
qm template 9000
```

| Setting | Rationale |
|---|---|
| `cpu host` | single node: full feature set, no live-migration constraint ([ADR-0006](../decisions/0006-vm-baseline.md)) |
| `virtio-scsi-single` | one controller per disk, enables IO threads |
| `discard=on,ssd=1` | guest TRIM returns freed blocks to the LVM-thin pool |
| `serial0` + `vga serial0` | serial console, as expected by Ubuntu cloud images |

## Verify

```bash
sudo qm config 9000
```

Expected: `template: 1`, `scsihw: virtio-scsi-single`, `scsi0: local-lvm:base-9000-disk-0,discard=on,size=3584M,ssd=1`,
`ide2: local-lvm:vm-9000-cloudinit,media=cdrom`, `cpu: host`, `agent: enabled=1`, `serial0: socket`, `vga: serial0`.

Terraform VM definitions must declare the same `scsihw`, disk interface, `discard`, `ssd` and CPU type; any difference shows up as
a permanent in-place change on every plan.
