{
  inputs,
  pkgs,
}:
pkgs.testers.runNixOSTest {
  name = "stableos-impermanence";

  node.specialArgs = {
    inherit inputs;
  };

  nodes.machine =
    {
      lib,
      ...
    }:
    {
      imports = [
        ../modules/base.nix
        ../modules/impermanence.nix
        ../modules/services.nix
        ../modules/updates.nix
      ];

      networking.hostName = "vm-test";

      # Use a headless profile in QEMU while still exercising base, impermanence,
      # tailscale, updates, and core tools.
      stableos = {
        onepassword.enable = false;
        user.hashedPasswordFile = lib.mkForce null;
      };

      users.users.nate.password = "test";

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

    # Core CLI tools and ADR 0019 (uutils-coreutils)
    machine.succeed("fish --version")
    machine.succeed("hx --version")
    machine.succeed("alacritty --version")
    machine.succeed("direnv --version")
    ls_version = machine.succeed("ls --version")
    assert "uutils" in ls_version.lower(), f"Expected uutils ls, got: {ls_version}"

    # Core services and staged auto-upgrade timer (ADR 0013, ADR 0021)
    machine.wait_for_unit("tailscaled.service")
    machine.succeed("systemctl is-enabled nixos-upgrade.timer")

    # Record machine-id and write both an ephemeral root file and persisted files
    machine_id_before = machine.succeed("cat /etc/machine-id").strip()
    assert machine_id_before, "Expected non-empty /etc/machine-id"

    machine.succeed("echo drift > /etc/ephemeral-drift-test")
    machine.succeed("echo keep > /persist/keep-me-test")
    machine.succeed("echo tailscale-state > /var/lib/tailscale/persist-test")

    # Reboot and verify impermanence: ephemeral root resets, /persist survives
    machine.reboot()
    machine.wait_for_unit("multi-user.target")

    machine.fail("test -e /etc/ephemeral-drift-test")
    assert machine.succeed("cat /persist/keep-me-test").strip() == "keep"
    assert machine.succeed("cat /var/lib/tailscale/persist-test").strip() == "tailscale-state"

    machine_id_after = machine.succeed("cat /etc/machine-id").strip()
    assert machine_id_before == machine_id_after, (
        f"machine-id changed across reboot: {machine_id_before} != {machine_id_after}"
    )
  '';
}
