{
  config,
  lib,
  ...
}:
let
  cfg = config.stableos.tailscale;
in
{
  options.stableos.tailscale = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable Tailscale private mesh networking.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ref: ADR 0013 (Tailscale private mesh networking)
    services.tailscale.enable = true;
    networking.firewall = {
      trustedInterfaces = [ "tailscale0" ];
      allowedUDPPorts = [ config.services.tailscale.port ];
    };
    stableos.impermanence.extraDirectories = [
      "/var/lib/tailscale"
    ];
  };
}
