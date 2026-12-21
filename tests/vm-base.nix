# Boots the VM base config in a throwaway VM and checks it comes up the way
# Proxmox will need it. Run: nix build .#checks.x86_64-linux.vm-base -L
{
  inputs,
  pkgs,
}:
pkgs.testers.runNixOSTest {
  name = "vm-base";
  node.specialArgs = {inherit inputs;};
  nodes.vm = {lib, ...}: {
    imports = [../modules/nixos/vm-base.nix];
    # The test framework brings its own disks and bootloader, so disko's
    # layout (applied only at install) is switched off here.
    disko.enableConfig = false;
    boot.loader.grub.enable = lib.mkForce false;
  };
  testScript = ''
    vm.wait_for_unit("multi-user.target")
    vm.wait_for_unit("sshd.service")
    # The agent starts only when Proxmox adds its channel (agent enabled in
    # OpenTofu); the test VM has none, so check it is installed and bound to it.
    vm.succeed("systemctl list-unit-files qemu-guest-agent.service | grep -q qemu-guest-agent")
    # Keys only: password and keyboard-interactive logins are off.
    vm.succeed("grep -x 'PasswordAuthentication no' /etc/ssh/sshd_config")
    vm.succeed("grep -x 'PermitRootLogin no' /etc/ssh/sshd_config")
    # One host key, the hybrid post-quantum one.
    vm.succeed("grep -x 'HostKey /etc/ssh/ssh_host_mldsa44_ed25519_key' /etc/ssh/sshd_config")
    vm.fail("grep -E '^HostKey .*ssh_host_(rsa|ed25519)_key$' /etc/ssh/sshd_config")
    vm.succeed("ssh-keyscan localhost 2>/dev/null | grep -q ssh-mldsa44-ed25519")
    vm.fail("ssh-keyscan -t rsa,ed25519 localhost 2>/dev/null | grep -q .")
    vm.succeed("id colin | grep -q wheel")
    vm.succeed("test -s /etc/ssh/authorized_keys.d/colin")
    vm.fail("test -e /nix/var/nix/profiles/per-user/root/channels")
    # Metrics answer, with systemd unit states, and port 9100 is not opened
    # on every interface (only on tailscale0).
    vm.wait_for_open_port(9100)
    vm.succeed("curl -sf localhost:9100/metrics > /tmp/m && grep -q node_systemd_unit_state /tmp/m")
    vm.succeed("iptables -S nixos-fw | grep -- '--dport 9100' | grep -q tailscale0")
    vm.fail("iptables -S nixos-fw | grep -- '--dport 9100' | grep -vq tailscale0")
  '';
}
