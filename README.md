# Terraform Homelab (Proxmox)

Terraform creates Ubuntu 26.04 VMs on a Proxmox node. Each VM:

- is built from the official **Ubuntu cloud image**, imported straight into its own disk (no template, no cloning, no ISO installer)
- gets a static IP, an `ubuntu` user (password + SSH key) and qemu-guest-agent through **cloud-init**
- runs `cloud-init/userdata.sh` on first boot, which installs **Tailscale** and joins your tailnet with an auth key

Terraform state is stored in **Cloudflare R2**. All secrets live in `terraform.env`, which is never committed.

| VM | ID | LAN IP | CPU / RAM / Disk |
|---|---|---|---|
| webserver-01 | 200 | 192.168.0.200 | 2 / 3 GB / 50 GB |
| ansible-01 | 201 | 192.168.0.201 | 1 / 1 GB / 20 GB |
| ftp-01 | 202 | 192.168.0.202 | 1 / 1 GB / 30 GB |

---

## Project layout

```
.
├── cloud.tf                      # R2 backend + state locking (endpoint from AWS_ENDPOINT_URL_S3)
├── versions.tf                   # Terraform 1.15.8 + bpg/proxmox ~> 0.117.0
├── provider.tf                   # Proxmox API token + SSH (SSH is needed to upload snippets)
├── variables.tf                  # all inputs (secrets come in as TF_VAR_* from terraform.env)
├── locals.tf                     # network settings, the VM list, rendered cloud-init per VM
├── vm.tf                         # image download, snippet upload, the VMs themselves
├── outputs.tf                    # VM summary + ssh command
├── cloud-init/
│   ├── user-data.yaml.tftpl      # cloud-config: hostname, user, password, SSH key, packages
│   └── userdata.sh               # first-boot script: guest agent + Tailscale
└── terraform.env                 # SECRETS, git-ignored, never commit
```

How it fits together:

```
terraform apply
  ├─ proxmox_download_file      → local:import/ubuntu-26.04-server-cloudimg-amd64.qcow2 (downloaded once)
  ├─ proxmox_..._file (x3)      → local:snippets/<name>-user-data.yaml (uploaded over SSH)
  └─ proxmox_..._vm (x3)        → disk imported from the image, cloud-init drive, static IP
                                    └─ first boot: cloud-init → user + key → userdata.sh → tailscale up
```

---

## 1. One-time Proxmox setup

Run these on the Proxmox host as root.

### 1.1 Storage content types
`local` must allow **Snippets** and **Import**:

```bash
pvesm set local --content backup,vztmpl,iso,snippets,images,import
```
(Or in the UI: Datacenter → Storage → local → Edit → Content.)

### 1.2 Role, user and API token

```bash
# Role used by Terraform
pveum role add TerraformVM -privs "Datastore.Allocate,Datastore.AllocateSpace,Datastore.AllocateTemplate,Datastore.Audit,Sys.AccessNetwork,VM.Allocate,VM.Audit,VM.Clone,VM.Config.CDROM,VM.Config.CPU,VM.Config.Cloudinit,VM.Config.Disk,VM.Config.HWType,VM.Config.Memory,VM.Config.Network,VM.Config.Options,VM.Console,VM.GuestAgent.Audit,VM.PowerMgmt"

# User + token (privilege separation on: the token only gets what BOTH user and token are granted)
pveum user add terraform@pve
pveum user token add terraform@pve terraform-token --privsep 1   # copy the secret it prints

# Grant permissions to the user AND the token
for p in /nodes/pve /storage/local /storage/local-lvm /vms; do
  pveum acl modify $p --users terraform@pve --roles TerraformVM
  pveum acl modify $p --tokens 'terraform@pve!terraform-token' --roles TerraformVM
done

# Allow use of the vmbr0 bridge
pveum acl modify /sdn/zones/localnetwork --users terraform@pve --roles PVESDNUser
pveum acl modify /sdn/zones/localnetwork --tokens 'terraform@pve!terraform-token' --roles PVESDNUser
```

> `Sys.AccessNetwork` and `Datastore.AllocateTemplate` are what let Terraform download the cloud image. Without them you get `HTTP 403 Permission check failed`.

### 1.3 SSH access for Terraform
The provider uploads snippets over SSH as `root`, using your **ssh-agent**:

```bash
# on your workstation
ssh-copy-id root@192.168.0.254
ssh-add ~/.ssh/id_ed25519
ssh root@192.168.0.254 hostname    # must print "pve" without asking for a password
```

---

## 2. Workstation setup (first device)

### 2.1 Install tools
- **Terraform 1.15.8 exactly** (`versions.tf` pins `required_version = "= 1.15.8"`)
  - Easiest is [tfenv](https://github.com/tfutils/tfenv): `tfenv install 1.15.8 && tfenv use 1.15.8`
- An SSH key pair at `~/.ssh/id_ed25519` (`ssh-keygen -t ed25519` if you don't have one)
- `openssl` (to make a password hash)

### 2.2 Cloudflare R2
1. Create a bucket called **`terraform-state`**.
2. R2 → Manage API tokens → create a token with **Object Read & Write** on that bucket.
3. Write down the **Access Key ID**, **Secret Access Key** and your **Account ID**.

### 2.3 Tailscale auth key
https://login.tailscale.com/admin/settings/keys → **Generate auth key** → tick **Reusable** (one key works for every VM). Pre-approved and tagged are optional.

### 2.4 Fill in `terraform.env`

```bash
# Proxmox
export TF_VAR_proxmox_endpoint="https://192.168.0.254:8006/"
export TF_VAR_proxmox_api_token="terraform@pve!terraform-token=<token-secret>"
export TF_VAR_proxmox_insecure="true"
export TF_VAR_proxmox_ssh_username="root"

# VM login password: generate with `openssl passwd -6`. Keep SINGLE quotes ($ signs!)
export TF_VAR_vm_password_hash='$6$....'

# Tailscale
export TF_VAR_tailscale_auth_key="tskey-auth-...."
# export TF_VAR_tailscale_extra_args="--ssh --advertise-tags=tag:homelab"

# Cloudflare R2
export AWS_ACCESS_KEY_ID="<r2-access-key>"
export AWS_SECRET_ACCESS_KEY="<r2-secret-key>"
export AWS_DEFAULT_REGION="auto"
export R2_ACCOUNT_ID="<cloudflare-account-id>"
export AWS_ENDPOINT_URL_S3="https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"
```

### 2.5 Deploy

```bash
cd terraform-homelab
source terraform.env          # needed in every new terminal
terraform init
terraform plan                # review: creates 1 image + N snippets + N VMs
terraform apply
```

Wait about 2–3 minutes after apply for first boot (cloud-init + Tailscale) to finish.

### 2.6 Log in

```bash
ssh ubuntu@192.168.0.200        # your SSH key works, or type the password
ssh ubuntu@webserver-01         # same thing over Tailscale (MagicDNS)
```

Check that first boot worked (on the VM):

```bash
cloud-init status               # → status: done
sudo cat /var/log/userdata.log  # output of userdata.sh
tailscale status
```

---

## 3. Using Terraform from another device

State is in R2, so any device with the same secrets sees the same infrastructure.

1. **Install Terraform 1.15.8** (see 2.1).
2. **Get the code** onto the new device (git clone, or copy the folder **without** `.terraform/`).
3. **Copy `terraform.env` over securely** (password manager, `scp`, USB). **Never** put it in git or chat.
4. **SSH key for Proxmox**: the new device needs its own key authorised on Proxmox:
   ```bash
   ssh-keygen -t ed25519               # if the device has no key
   ssh-copy-id root@192.168.0.254
   ssh-add ~/.ssh/id_ed25519
   ssh root@192.168.0.254 hostname     # → pve
   ```
5. **Use the same public key for the VMs.** Terraform reads `~/.ssh/id_ed25519.pub` into cloud-init. If this device has a different key, `plan` shows the snippets changing. Either:
   - copy the original `id_ed25519.pub` to the new device and point at it:
     `export TF_VAR_ssh_public_key_file="~/.ssh/homelab_vm_key.pub"` (add this to `terraform.env`), **or**
   - accept the snippet update. It's harmless: running VMs are not rebuilt, and cloud-init only runs on first boot.
6. **Initialise and check:**
   ```bash
   source terraform.env
   terraform init
   terraform plan        # should say: No changes. Your infrastructure matches the configuration.
   ```
7. **SSH into VMs from the new device:** use the password, then optionally add the new key:
   `ssh-copy-id ubuntu@192.168.0.200`

> 🔒 State locking is on (`use_lockfile = true`). If another device is running plan/apply you'll get
> `Error acquiring the state lock`. Wait and retry. If a crash left a stale lock:
> `terraform force-unlock <LOCK_ID>` (the ID is in the error message).

---

## 4. Creating a new VM

Everything is driven by the `vms` map in `locals.tf`.

1. **Choose a free VM ID and IP** (check the Proxmox UI and your router's DHCP range).
2. **Add an entry** to `locals.tf`:
   ```hcl
   vms = {
     # ...existing VMs...

     monitoring = {                 # key = short name, used for snippet name + tag
       vm_id     = 203
       hostname  = "monitoring-01"
       ip        = "192.168.0.203"
       cores     = 2
       memory    = 2048             # MB
       disk_size = 30               # GB
     }
   }
   ```
3. **Make sure your Tailscale auth key is still valid** (reusable keys expire after 90 days by default). If not, generate a new one and update `TF_VAR_tailscale_auth_key`.
   Updating the key only refreshes the snippets; existing VMs are not touched.
4. **Plan and apply:**
   ```bash
   source terraform.env
   terraform plan      # expect: 2 to add (snippet + VM), 0 to change, 0 to destroy
   terraform apply
   ```
5. **Wait ~2 minutes and log in:** `ssh ubuntu@192.168.0.203`

> If `plan` shows **changes or destroys** on existing VMs, stop and check before applying.

### Changing a VM
- **CPU / RAM / disk size:** edit the values in `locals.tf`, then `plan` + `apply`. Disks can only **grow**.
- **Changing `userdata.sh` or the cloud-config does not affect existing VMs.** cloud-init runs only on first boot. To apply it, rebuild the VM (below) or make the change by hand / with Ansible.

### Rebuilding a VM from scratch (wipes its disk!)
```bash
terraform apply -replace='proxmox_virtual_environment_vm.ubuntu["ftp"]'
ssh-keygen -R 192.168.0.202     # the rebuilt VM has a new host key
```
Remove the old Tailscale machine in the admin console afterwards, or the new one joins as `ftp-01-1`.

### Deleting a VM
Remove its entry from `locals.tf`, then `plan` (expect: destroy VM + snippet) and `apply`. Also remove it from the Tailscale admin console.

---

## 5. Troubleshooting

| Problem | Fix |
|---|---|
| `HTTP 403 Permission check failed` when downloading the image | The token lacks `Sys.AccessNetwork` / `Datastore.AllocateTemplate`. See 1.2. Remember the user **and** the token both need the role (privsep). |
| SSH / snippet upload errors | `ssh-add -l` shows your key? `ssh root@192.168.0.254` works without a password? |
| `No valid credential sources` / backend errors | You forgot `source terraform.env` in this terminal. |
| `Error acquiring the state lock` | Another device or terminal is running plan/apply. Wait. If nothing is running (crash), `terraform force-unlock <LOCK_ID>`. |
| `Unsupported Terraform Core version` | Install exactly 1.15.8. |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | The VM was recreated: `ssh-keygen -R <ip>` |
| VM not in Tailscale | On the VM: `sudo cat /var/log/userdata.log`. Usually an expired or used-up auth key. Fix with `sudo tailscale up --auth-key=<new key>`. |
| Apply waits a long time on the VM | Terraform waits (up to 15 min) for qemu-guest-agent. Check the VM console in Proxmox for cloud-init errors. |
| Wrong password | It's the hash in `TF_VAR_vm_password_hash`. It only applies at first boot; change it on the VM with `passwd`. |
