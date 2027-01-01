# Evaluation check for:
# 1. Composing multiple stableOS profiles (`server` + `base`, and `desktop` + `server`)
#    without duplicate module declarations (verifies explicit module `key`s in flake.nix).
# 2. Enabling `stableos.tangUnlock` so CI evaluates the full `mkIf` block and asserts that
#    the overridden `cryptsetup-clevis-cryptroot` unit still carries upstream ordering
#    before `systemd-cryptsetup@cryptroot.service`.
{
  nixpkgs,
  self,
  pkgs,
}:
let
  inherit (nixpkgs) lib;

  dummySecret = pkgs.writeText "dummy-cryptroot.jwe" "dummy-jwe";

  tangSystem = lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      self.nixosModules.server
      self.nixosModules.base
      {
        networking.hostName = "tang-eval-test";
        stableos.tangUnlock = {
          enable = true;
          device = "cryptroot";
          secretFile = dummySecret;
          initrdKernelModules = [ "e1000e" ];
        };
      }
    ];
  };

  combinedProfilesSystem = lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      self.nixosModules.desktop
      self.nixosModules.server
      {
        networking.hostName = "combined-profiles-test";
      }
    ];
  };

  tangCfg = tangSystem.config;
  clevisUnit = tangCfg.boot.initrd.systemd.services."cryptsetup-clevis-cryptroot";
  combinedCfg = combinedProfilesSystem.config;
in
assert lib.assertMsg tangCfg.boot.initrd.clevis.enable
  "Expected boot.initrd.clevis.enable to be true";
assert lib.assertMsg tangCfg.boot.initrd.clevis.useTang
  "Expected boot.initrd.clevis.useTang to be true";
assert lib.assertMsg
  (builtins.elem "systemd-cryptsetup@cryptroot.service" (clevisUnit.before or [ ]))
  "Expected cryptsetup-clevis-cryptroot to remain ordered before systemd-cryptsetup@cryptroot.service";
assert lib.assertMsg (lib.hasInfix ''while [ "$attempt" -le 12 ]; do'' clevisUnit.script)
  "Expected bounded retry loop in cryptsetup-clevis-cryptroot script";
assert lib.assertMsg (
  tangCfg.boot.initrd.systemd.network.networks."10-lan".linkConfig.RequiredFamilyForOnline == "ipv4"
) "Expected initrd 10-lan network to require IPv4";
assert lib.assertMsg (builtins.elem "e1000e" tangCfg.boot.initrd.availableKernelModules)
  "Expected initrdKernelModules to propagate to boot.initrd.availableKernelModules";
assert lib.assertMsg (
  combinedCfg.environment.persistence ? "/persist"
) "Expected desktop + server profile combination to evaluate cleanly";
pkgs.runCommand "stableos-module-eval" { } ''
  echo "tang-unlock and multi-profile module eval passed" > "$out"
''
