# Unattended LUKS unlock in initrd via Clevis and a LAN Tang server (NBDE).
# Ref: ADR 0026 (Opt-in Network-Bound Disk Encryption)
#
# Opt-in and standalone: usable both through stableOS profiles (where disko owns
# `boot.initrd.luks.devices.cryptroot`) and by external NixOS hosts importing
# `stableOS.nixosModules.tang-unlock` directly.
{
  config,
  lib,
  ...
}:
let
  cfg = config.stableos.tangUnlock;
in
{
  options.stableos.tangUnlock = {
    enable = lib.mkEnableOption "unattended LUKS unlock in initrd via Clevis and a LAN Tang server";

    device = lib.mkOption {
      type = lib.types.strMatching "^[a-zA-Z0-9_-]+$";
      default = "cryptroot";
      description = "LUKS mapper name under boot.initrd.luks.devices to unlock via Clevis.";
    };

    secretFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to the Clevis JWE file (for example ./cryptroot.jwe) bundled into initrd secrets.";
    };

    initrdKernelModules = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "e1000e" ];
      description = "NIC kernel modules required in initrd to reach the LAN Tang server.";
    };

    interfaceType = lib.mkOption {
      type = lib.types.str;
      default = "ether";
      description = "systemd-networkd Match.Type for the initrd network interface.";
    };

    waitOnlineTimeout = lib.mkOption {
      type = lib.types.ints.positive;
      default = 90;
      description = "Seconds systemd-networkd-wait-online waits for IPv4 in initrd (handles router reboot after a power outage).";
    };

    maxAttempts = lib.mkOption {
      type = lib.types.ints.positive;
      default = 12;
      description = "Maximum Clevis decrypt attempts before falling back to the console LUKS passphrase prompt.";
    };

    retryDelaySeconds = lib.mkOption {
      type = lib.types.ints.positive;
      default = 5;
      description = "Seconds to sleep between failed Clevis decrypt attempts.";
    };

    flushBeforeStage2 = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Clear the initrd DHCP lease before stage 2 so stage-2 networking takes over cleanly.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.secretFile != null;
        message = "stableos.tangUnlock.secretFile must be set when stableos.tangUnlock.enable is true.";
      }
    ];

    boot.initrd = {
      availableKernelModules = cfg.initrdKernelModules;

      network = {
        enable = true;
        inherit (cfg) flushBeforeStage2;
      };

      systemd = {
        network = {
          enable = true;
          networks."10-lan" = {
            matchConfig.Type = cfg.interfaceType;
            networkConfig = {
              DHCP = "ipv4";
              # Wait for IPv4 specifically; otherwise IPv6 RA marks the interface online
              # before DHCPv4 completes and clevis fails to reach Tang's IPv4 address.
              IPv6AcceptRA = false;
            };
            linkConfig.RequiredFamilyForOnline = "ipv4";
          };
          wait-online = {
            anyInterface = true;
            timeout = cfg.waitOnlineTimeout;
          };
        };

        # Upstream NixOS cryptsetup-clevis-* is single-shot with no retries. Bound the
        # retry loop so hosts wait for a LAN Tang server to finish booting after a power
        # outage before falling back to the console LUKS passphrase prompt.
        services."cryptsetup-clevis-${cfg.device}".script = lib.mkForce ''
          mkdir -p /clevis-${cfg.device}
          mount -t ramfs none /clevis-${cfg.device}
          umask 277
          attempt=1
          while [ "$attempt" -le ${toString cfg.maxAttempts} ]; do
            if clevis decrypt < /etc/clevis/${cfg.device}.jwe > /clevis-${cfg.device}/decrypted.tmp; then
              mv /clevis-${cfg.device}/decrypted.tmp /clevis-${cfg.device}/decrypted
              exit 0
            fi
            rm -f /clevis-${cfg.device}/decrypted.tmp
            if [ "$attempt" -lt ${toString cfg.maxAttempts} ]; then
              sleep ${toString cfg.retryDelaySeconds}
            fi
            attempt=$((attempt + 1))
          done
          exit 1
        '';
      };

      clevis = {
        enable = true;
        useTang = true;
        # String interpolation copies the JWE into its own store path with context so
        # append-initrd-secrets keeps it realized and GC-rooted (raw path values lose
        # context under toString in stage-1.nix).
        devices.${cfg.device}.secretFile = "${cfg.secretFile}";
      };
    };
  };
}
