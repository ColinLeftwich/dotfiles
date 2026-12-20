# tofu

OpenTofu config for the Proxmox host: the installer ISO and one VM per
service. Provider: `bpg/proxmox`, pinned in `versions.tf`.

## Run

Credentials come from the environment, never from files in this repo. The API
token is kept in sops/Bitwarden; load it into the shell only for the run.

```sh
export PROXMOX_VE_ENDPOINT="https://<proxmox-host>:8006/"
export PROXMOX_VE_API_TOKEN="user@realm!tokenid=<secret>"   # from sops/Bitwarden
# Only while Proxmox still uses its self-signed certificate:
export PROXMOX_VE_INSECURE=true

nix shell nixpkgs#opentofu
tofu -chdir=tofu init
tofu -chdir=tofu plan
tofu -chdir=tofu apply
```

One-time Proxmox setup: the `local` storage must allow the `ISO image` content
type (Datacenter > Storage > local > Content; on by default), or the installer
download fails. A new VM boots the installer from its empty disk's fallback;
nixos-anywhere then installs the VM's config.

## Add a VM

Add one entry to `local.vms` in `vms.tf` (unique `vm_id`, memory in MiB, disk in
GB), check the RAM total in the comment still fits, then plan and apply.

## Retire a VM

Every service VM has `prevent_destroy`, so deleting its entry makes `plan`
fail on purpose. The `retired = true` flow is a later step and is not built
yet. Until then, retiring is done by hand and deliberately.

The `test` VM has no `prevent_destroy`: remove it with
`tofu -chdir=tofu destroy -target=proxmox_virtual_environment_vm.test`.

## State

State is local (`tofu/terraform.tfstate`) for now. It must never be committed:
`.gitignore` excludes it, along with `.terraform/` and `*.tfvars`.
`.terraform.lock.hcl` is committed, since it pins the provider checksums.
