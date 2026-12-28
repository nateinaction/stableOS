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

  config = lib.mkIf cfg.onepassword.enable {
    # Ref: ADR 0022 (Nix-native software delivery, supersedes ADR 0015)
    stableos.nixpkgs.allowedUnfreePackages = allowedUnfree;

    programs = {
      _1password.enable = true;
      _1password-gui = {
        enable = true;
        polkitPolicyOwners = [ cfg.user.name ];
      };
    };
  };
}
