# Evaluation check for the reusable `nixosModules.macbook-air-6-2` hardware module
# composed on top of `nixosModules.desktop`. Kept after removing the personal
# `hosts/macbook-air` entry so CI still evaluates the full hardware derivation
# graph and asserts its drivers, services, and unfree/insecure allowlists.
{
  nixpkgs,
  self,
  pkgs,
}:
let
  inherit (nixpkgs) lib;

  macbookSystem = lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      self.nixosModules.desktop
      self.nixosModules.macbook-air-6-2
      {
        networking.hostName = "macbook-air-6-2-eval";
      }
    ];
  };

  cfg = macbookSystem.config;
  toplevelDrv = builtins.unsafeDiscardStringContext cfg.system.build.toplevel.drvPath;
in
assert lib.assertMsg cfg.services.mbpfan.enable "Expected mbpfan to be enabled by macbook-air-6-2";
assert lib.assertMsg cfg.services.thermald.enable
  "Expected thermald to be enabled by macbook-air-6-2";
assert lib.assertMsg (
  cfg.systemd.services ? macbook-sdreader-suspend && cfg.systemd.services ? macbook-sdreader-recover
) "Expected macbook-sdreader suspend/recover services";
assert lib.assertMsg (builtins.elem "broadcom-sta" cfg.stableos.nixpkgs.allowedUnfreePackages)
  "Expected broadcom-sta in allowedUnfreePackages";
assert lib.assertMsg (builtins.elem "broadcom-sta" cfg.stableos.nixpkgs.allowedInsecurePackages)
  "Expected broadcom-sta in allowedInsecurePackages";
assert lib.assertMsg (lib.hasSuffix ".drv" toplevelDrv) "Expected macbook-air-6-2 toplevel drvPath";
pkgs.runCommand "stableos-macbook-air-6-2-eval" { } ''
  printf '%s\n' ${lib.escapeShellArg toplevelDrv} > "$out"
''
