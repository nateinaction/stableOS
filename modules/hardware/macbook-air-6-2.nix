{
  config,
  pkgs,
  ...
}:
let
  sdreaderRecover = pkgs.writers.writePython3Bin "macbook-sdreader-recover" {
    flakeIgnore = [
      "E501"
      "W503"
    ];
  } (builtins.readFile ./macbook-sdreader-recover.py);

  sdreaderPath = [
    pkgs.systemd
    pkgs.udisks
    pkgs.util-linux
  ];
in
{
  # Ref: https://github.com/nateinaction/stableOS/issues/38
  # Broadcom BCM4360 WiFi requires the proprietary broadcom_sta driver, which
  # nixpkgs marks both unfree and insecure (CVE-2019-9501/9502). Scope the
  # exception strictly to broadcom-sta on this hardware module.
  stableos.nixpkgs = {
    allowedUnfreePackages = [ "broadcom-sta" ];
    allowedInsecurePackages = [ "broadcom-sta" ];
  };

  boot = {
    extraModulePackages = [ config.boot.kernelPackages.broadcom_sta ];
    kernelModules = [
      "applesmc"
      "wl"
    ];
    blacklistedKernelModules = [
      "b43"
      "bcma"
      "brcmsmac"
      "ssb"
    ];
    # Disable USB 3.0 Link Power Management (U1/U2) on the Apple Internal
    # Memory Card Reader (05ac:8406), which otherwise triggers Data phase CRC
    # write errors.
    kernelParams = [ "usbcore.quirks=05ac:8406:k" ];
  };

  hardware.cpu.intel.updateMicrocode = true;
  services.mbpfan.enable = true;

  systemd.services = {
    macbook-sdreader-suspend = {
      description = "Unmount Apple SD Card Reader (05ac:8406) partitions before sleep";
      before = [ "sleep.target" ];
      wantedBy = [ "sleep.target" ];
      path = sdreaderPath;
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${sdreaderRecover}/bin/macbook-sdreader-recover suspend";
      };
    };

    macbook-sdreader-recover = {
      description = "Power-cycle Apple SD Card Reader (05ac:8406) and remount after resume";
      after = [
        "suspend.target"
        "hibernate.target"
        "hybrid-sleep.target"
        "suspend-then-hibernate.target"
      ];
      wantedBy = [
        "suspend.target"
        "hibernate.target"
        "hybrid-sleep.target"
        "suspend-then-hibernate.target"
      ];
      path = sdreaderPath;
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${sdreaderRecover}/bin/macbook-sdreader-recover resume";
      };
    };
  };
}
