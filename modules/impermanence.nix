{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.stableos.impermanence;
in
{
  imports = [
    inputs.impermanence.nixosModules.impermanence
  ];

  options.stableos.impermanence = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Mount an ephemeral root filesystem and persist only allowlisted paths under persistPath.";
    };

    persistPath = lib.mkOption {
      type = lib.types.str;
      default = "/persist";
      description = "Persistent storage mountpoint backing allowlisted system state.";
    };

    extraDirectories = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.str lib.types.attrs);
      default = [ ];
      description = "Additional module- or host-specific directories to persist across reboots.";
    };

    extraFiles = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.str lib.types.attrs);
      default = [ ];
      description = "Additional module- or host-specific files to persist across reboots.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ref: ADR 0020 (Build on NixOS with impermanence)
    # /home is persisted on its own Btrfs subvolume (@home); this allowlist
    # covers core machine-local state under /etc and /var. Optional service
    # modules (desktop, flatpak, tailscale) append their own paths via
    # extraDirectories.
    environment.persistence.${cfg.persistPath} = {
      hideMounts = true;
      directories = [
        "/etc/NetworkManager/system-connections"
        "/var/lib/nixos"
        "/var/lib/systemd/coredump"
        "/var/lib/systemd/timers"
      ]
      ++ cfg.extraDirectories;

      files = [
        "/etc/machine-id"
      ]
      ++ cfg.extraFiles;
    };

    # Persist SSH host keys directly under persistPath rather than bind-mounting
    # /etc/ssh, which would hide NixOS-generated /etc/ssh/sshd_config.
    services.openssh.hostKeys = lib.mkDefault [
      {
        path = "${cfg.persistPath}/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
      {
        path = "${cfg.persistPath}/etc/ssh/ssh_host_rsa_key";
        bits = 4096;
        type = "rsa";
      }
    ];
  };
}
