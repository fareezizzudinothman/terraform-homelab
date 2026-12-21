#!/usr/bin/env bash
# Rendered by Terraform (templatefile) and run once by cloud-init on first boot.
# Template variables: hostname, tailscale_auth_key, tailscale_extra_args
set -euo pipefail
exec > >(tee -a /var/log/userdata.log) 2>&1

echo "=== userdata.sh start: $(date -Is) on ${hostname} ==="

# QEMU guest agent (lets Proxmox/Terraform see the VM's IPs)
systemctl enable --now qemu-guest-agent

# Tailscale
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
fi
systemctl enable --now tailscaled

tailscale up \
  --auth-key="${tailscale_auth_key}" \
  --hostname="${hostname}" ${tailscale_extra_args}

tailscale status || true

echo "=== userdata.sh done: $(date -Is) ==="

# Remove this script: it contains the Tailscale auth key
rm -f -- "$0"
