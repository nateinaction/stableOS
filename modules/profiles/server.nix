{
  lib,
  ...
}:
{
  imports = [
    ./base.nix
  ];

  # Headless server defaults layered on top of the shared stableOS base.
  services.openssh = {
    enable = lib.mkDefault true;
    settings = {
      PasswordAuthentication = lib.mkDefault false;
      PermitRootLogin = lib.mkDefault "no";
    };
  };
}
