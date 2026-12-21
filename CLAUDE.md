# CLAUDE.md

Terraform project that creates Ubuntu 26.04 VMs on a single Proxmox VE 9 node (`pve`, 192.168.0.254) from the Ubuntu **cloud image**, with first-boot setup by cloud-init and Tailscale. README.md has the full human setup guide.

## Hard rules
- **Never run `terraform apply` / `destroy` / `-replace` unless the user explicitly says to in this conversation.** `plan`, `validate` and `fmt` are fine.
- **Never print, commit or send the contents of `terraform.env`** (Proxmox token, R2 keys, Tailscale key, password hash). It's git-ignored; keep it that way.
- **Don't change Proxmox permissions/roles** (`pveum ...`) without asking first.
- The user does **not** want Proxmox VM templates/cloning. VMs import the cloud image directly via `disk.import_from`.

## Commands
```bash
source terraform.env        # required in every shell: TF_VAR_* + AWS_* for the R2 backend
terraform fmt && terraform validate
terraform plan
```
Terraform is pinned to **exactly 1.15.8**; provider `bpg/proxmox ~> 0.117.0`.

## Layout
- `cloud.tf`: S3 backend on Cloudflare R2. Endpoint comes from the `AWS_ENDPOINT_URL_S3` env var (not hardcoded). State locking via `use_lockfile = true` (lock object `terraform.tfstate.tflock` in R2). Never `force-unlock` without asking.
- `provider.tf`: API token auth + `ssh { agent = true }`. SSH is required because snippets can't be uploaded via the API.
- `locals.tf`: **the `vms` map is the single source of truth** (vm_id, hostname, ip, cores, memory MB, disk GB). Network: 192.168.0.0/24, gw/DNS 192.168.0.1. Also renders the per-VM cloud-init.
- `vm.tf`: `proxmox_download_file` (cloud image → `local:import/*.qcow2`, `overwrite = false`), `proxmox_virtual_environment_file` (snippets, `local:snippets/<key>-user-data.yaml`), `proxmox_virtual_environment_vm` (`for_each = local.vms`).
- `cloud-init/user-data.yaml.tftpl`: cloud-config (hostname, `ubuntu` user with password hash + SSH key, `ssh_pwauth: true`, packages). Embeds userdata.sh as base64 via `write_files` and runs it from `runcmd`.
- `cloud-init/userdata.sh`: Terraform template run once at first boot. Starts qemu-guest-agent, installs Tailscale, runs `tailscale up --auth-key`, logs to `/var/log/userdata.log`, then deletes itself (it contains the auth key).

## Gotchas
- `userdata.sh` and the `.tftpl` go through `templatefile()`: `${x}` is a Terraform variable. Write bash vars as `$VAR`, or escape as `$${VAR}`. `$(cmd)` is fine.
- Custom `user_data_file_id` replaces Proxmox's generated user-data, so hostname/user/keys must be in the cloud-config. Network still comes from `initialization.ip_config` (Proxmox network-config).
- cloud-init runs **only on first boot**. Editing templates changes the snippets, not running VMs; a VM needs `-replace` to pick changes up (destructive).
- `agent.enabled = true`: apply waits for qemu-guest-agent (installed by cloud-init), so VM creation takes about a minute.
- Proxmox token uses privsep: effective perms = user ACL ∩ token ACL. The user's role is on `/nodes/pve`, `/storage/local`, `/storage/local-lvm`, `/vms`, not on `/`. The image download needs `Datastore.AllocateTemplate` + `Sys.AccessNetwork` (node-level) on role `TerraformVM`. Don't fall back to `Sys.Modify` on `/`.
- `local` storage must have `snippets` and `import` content enabled.
- Prefer non-deprecated resource names when the provider offers them (e.g. `proxmox_download_file`).
- Adding a VM = add an entry to `local.vms` with a unique `vm_id` and `ip`; plan should show only `+2` (snippet + VM).
- The SSH public key is read from `var.ssh_public_key_file` (default `~/.ssh/id_ed25519.pub`). A different key on another device shows as a snippet diff (harmless).
