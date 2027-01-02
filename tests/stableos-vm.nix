{
  self,
  pkgs,
}:
pkgs.testers.runNixOSTest {
  name = "stableos-impermanence";

  nodes.machine =
    {
      config,
      lib,
      ...
    }:
    {
      imports = [
        self.nixosModules.default
      ];

      networking.hostName = "vm-test";

      # Import the full default module and disable GUI/disko/Flatpak/1Password
      # so the test exercises both the module enable toggles and the headless
      # base + impermanence + tailscale + auto-upgrade stack.
      stableos = {
        desktop.enable = false;
        disk.enable = false;
        flatpak.enable = false;
        onepassword.enable = false;
        updates.flake = "github:nateinaction/stableOS#vm-test";
        user.hashedPasswordFile = lib.mkForce null;
      };

      services.openssh.enable = true;

      users.users.${config.stableos.user.name}.password = "test";

      # Mount an ephemeral tmpfs root (virtualisation.diskImage = null) plus a
      # persistent virtual disk at /persist so the test can verify that unlisted
      # root writes vanish across reboot while allowlisted /persist state survives.
      virtualisation = {
        diskImage = null;
        emptyDiskImages = [ 512 ];
        memorySize = 1024;
        fileSystems."/persist" = {
          device = "/dev/vda";
          fsType = "ext4";
          autoFormat = true;
          neededForBoot = true;
        };
      };
    };

  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")

    # Core CLI tools, default shell, and ADR 0019 / ADR 0022 (uutils-coreutils)
    machine.succeed("fish --version")
    machine.succeed("hx --version")
    machine.succeed("direnv --version")
    assert "warn_timeout 0s" in machine.succeed("direnv status")
    machine.succeed("grep -Fx 'Defaults lecture = never' /etc/sudoers")
    sudo_out = machine.succeed("su -s /bin/sh - user -c 'echo test | sudo -S true 2>&1'")
    assert "usual lecture" not in sudo_out.lower(), f"Unexpected sudo lecture: {sudo_out}"
    ls_version = machine.succeed("ls --version")
    assert "uutils" in ls_version.lower(), f"Expected uutils ls, got: {ls_version}"
    machine.succeed("test -d /nix/tmp")

    # Core services, OpenSSH host key persistence, and staged auto-upgrade timer
    machine.wait_for_unit("tailscaled.service")
    machine.wait_for_unit("sshd.service")
    machine.succeed("test -e /etc/ssh/sshd_config")
    machine.succeed("systemctl is-enabled nixos-upgrade.timer")

    # Record machine-id + SSH host key and write both ephemeral and persisted files
    machine_id_before = machine.succeed("cat /etc/machine-id").strip()
    assert machine_id_before, "Expected non-empty /etc/machine-id"
    ssh_host_key_before = machine.succeed("cat /persist/etc/ssh/ssh_host_ed25519_key.pub").strip()
    assert ssh_host_key_before, "Expected persisted SSH ed25519 host key"

    machine.succeed("echo drift > /etc/ephemeral-drift-test")
    machine.succeed("echo keep > /persist/keep-me-test")
    machine.succeed("echo tailscale-state > /var/lib/tailscale/persist-test")
    machine.succeed(
        "printf 'top-secret' | systemd-creds encrypt --with-key=host --name=test-cred - /persist/test.cred"
    )

    # Cold reboot (nixosTest runs QEMU with -no-reboot when booting without a
    # bootloader, so shutdown + start simulates a full power cycle wiping tmpfs /).
    machine.shutdown()
    machine.start()
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("sshd.service")

    machine.fail("test -e /etc/ephemeral-drift-test")
    assert machine.succeed("cat /persist/keep-me-test").strip() == "keep"
    assert machine.succeed("cat /var/lib/tailscale/persist-test").strip() == "tailscale-state"
    cred_after = machine.succeed(
        "systemd-creds decrypt --name=test-cred /persist/test.cred -"
    ).strip()
    assert cred_after == "top-secret", (
        f"systemd-creds decrypt mismatch after reboot: {cred_after}"
    )

    machine_id_after = machine.succeed("cat /etc/machine-id").strip()
    assert machine_id_before == machine_id_after, (
        f"machine-id changed across reboot: {machine_id_before} != {machine_id_after}"
    )
    ssh_host_key_after = machine.succeed("cat /persist/etc/ssh/ssh_host_ed25519_key.pub").strip()
    assert ssh_host_key_before == ssh_host_key_after, (
        f"SSH host key changed across reboot: {ssh_host_key_before} != {ssh_host_key_after}"
    )
  '';
}
