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

    trustInterface = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Add tailscale0 to networking.firewall.trustedInterfaces. Set false on hosts that enforce per-port firewall rules on tailscale0.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Open Tailscale's UDP port in the host firewall for direct peer-to-peer WireGuard connections.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ref: ADR 0013 (Tailscale private mesh networking)
    services.tailscale.enable = true;
    networking.firewall = {
      trustedInterfaces = lib.mkIf cfg.trustInterface [ "tailscale0" ];
      allowedUDPPorts = lib.mkIf cfg.openFirewall [ config.services.tailscale.port ];
    };
    stableos.impermanence.extraDirectories = [
      "/var/lib/tailscale"
    ];
  };
}
