{
  config,
  lib,
  ...
}:
let
  cfg = config.stableos.disk;

  btrfsMountOptions = [
    "compress=zstd"
    "noatime"
  ];

  btrfsContent = {
    type = "btrfs";
    extraArgs = [ "-f" ];
    subvolumes = {
      "@nix" = {
        mountpoint = "/nix";
        mountOptions = btrfsMountOptions;
      };
      "@persist" = {
        mountpoint = config.stableos.impermanence.persistPath;
        mountOptions = btrfsMountOptions;
      };
      "@home" = {
        mountpoint = "/home";
        mountOptions = btrfsMountOptions;
      };
      "@log" = {
        mountpoint = "/var/log";
        mountOptions = btrfsMountOptions;
      };
    }
    // cfg.extraSubvolumes;
  };
in
{
  options.stableos.disk = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Manage disk partitioning and ephemeral tmpfs root via disko.";
    };

    device = lib.mkOption {
      type = lib.types.str;
      default = "/dev/nvme0n1";
      description = "Target block device for the disko partition layout (prefer /dev/disk/by-id/... on real hardware).";
    };

    enableLuks = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Wrap the Btrfs partition in LUKS2 full-disk encryption.";
    };

    rootTmpfsSize = lib.mkOption {
      type = lib.types.str;
      default = "2G";
      description = "Size cap for the ephemeral tmpfs root filesystem.";
    };

    extraSubvolumes = lib.mkOption {
      type = lib.types.attrsOf lib.types.attrs;
      default = { };
      example = {
        "@tmp" = {
          mountpoint = "/tmp";
          mountOptions = [
            "compress=zstd"
            "noatime"
          ];
        };
      };
      description = "Additional Btrfs subvolumes merged into the root Btrfs pool.";
    };
  };

  config = lib.mkIf cfg.enable {
    disko.devices = {
      # Ephemeral RAM-backed root wiped cleanly on every boot (ADR 0020).
      nodev."/" = {
        fsType = "tmpfs";
        mountOptions = [
          "defaults"
          "size=${cfg.rootTmpfsSize}"
          "mode=755"
        ];
      };

      disk.main = {
        type = "disk";
        inherit (cfg) device;
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              size = "1G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };
            root = {
              size = "100%";
              content =
                if cfg.enableLuks then
                  {
                    type = "luks";
                    name = "cryptroot";
                    settings.allowDiscards = true;
                    content = btrfsContent;
                  }
                else
                  btrfsContent;
            };
          };
        };
      };
    };

    # Both mounts are required in stage-2 before systemd starts services so
    # impermanence can bind-mount /etc/machine-id, passwords, and host keys.
    fileSystems.${config.stableos.impermanence.persistPath}.neededForBoot = true;
    fileSystems."/var/log".neededForBoot = true;
  };
}
