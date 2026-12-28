{
  config,
  lib,
  ...
}:
let
  cfg = config.stableos;

  allowedUnfree = [
    "1password"
    "1password-cli"
    "1password-gui"
  ];
in
{
  options.stableos.onepassword = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable 1Password CLI and desktop app with polkit integration.";
    };
  };

  config = lib.mkMerge [
    {
      # Ref: ADR 0013 (Tailscale private mesh networking)
      services.tailscale.enable = true;
      networking.firewall = {
        trustedInterfaces = [ "tailscale0" ];
        allowedUDPPorts = [ config.services.tailscale.port ];
      };
    }

    (lib.mkIf cfg.onepassword.enable {
      # Ref: ADR 0015 (Password management), ADR 0022 (Nix-native software delivery)
      stableos.nixpkgs.allowedUnfreePackages = allowedUnfree;

      programs = {
        _1password.enable = true;
        _1password-gui = {
          enable = true;
          polkitPolicyOwners = [ cfg.user.name ];
        };
      };
    })
  ];
}
