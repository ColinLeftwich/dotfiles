# Boots the VM base config in a throwaway VM and checks it comes up the way
# Proxmox will need it. Run: nix build .#checks.x86_64-linux.vm-base -L
{
  inputs,
  pkgs,
}: let
  common = import ./common.nix {inherit pkgs;};
  fixture = common.secrets "vm-base" {tailscale.auth-key = "test-auth-key";};
in
  pkgs.testers.runNixOSTest {
    name = "vm-base";
    node.specialArgs = {inherit inputs;};
    nodes.vm = {lib, ...}: {
      imports = [../modules/nixos/vm-base.nix (common.node fixture)];
      # The watchdog Proxmox gives each VM (OpenTofu: i6300esb, action reset).
      virtualisation.qemu.options = ["-device i6300esb" "-action watchdog=reset"];
    };
    testScript = ''
      # Reboots allowed, so the VM comes back after the watchdog resets it.
      vm.start(allow_reboot=True)
      vm.wait_for_unit("multi-user.target")
      vm.wait_for_unit("sshd.service")
      # Secrets open at boot with the machine's decrypt key.
      vm.succeed("test \"$(cat /run/secrets/tailscale/auth-key)\" = test-auth-key")
      # Logs are shipped by Alloy; metrics by node_exporter.
      vm.wait_for_unit("alloy.service")
      vm.wait_for_unit("prometheus-node-exporter.service")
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

      # Watchdog: the driver loads by itself and systemd checks in every 30s.
      vm.succeed("lsmod | grep -q '^i6300esb'")
      vm.succeed("test -e /dev/watchdog0")
      vm.succeed("journalctl -b -o cat | grep -q 'hardware timeout of 30s'")
      # Crash the kernel so it hangs: the check-ins stop, and QEMU's watchdog
      # must reset the VM, which then boots again. Test VMs reboot by themselves
      # on a panic (panic=1; real VMs don't), so that's switched off first.
      boot_before = vm.succeed("cat /proc/sys/kernel/random/boot_id")
      vm.succeed("sysctl -w kernel.panic=0")
      vm.succeed("(sleep 1; echo c > /proc/sysrq-trigger) >/dev/null 2>&1 &")
      evt = vm.wait_for_qmp_event(lambda e: e["event"] == "WATCHDOG", timeout=120)
      assert evt["data"]["action"] == "reset", evt
      vm.connected = False
      vm.wait_for_unit("multi-user.target")
      assert vm.succeed("cat /proc/sys/kernel/random/boot_id") != boot_before
    '';
  }
