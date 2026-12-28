{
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

  resumeTargets = [
    "suspend.target"
    "hibernate.target"
    "hybrid-sleep.target"
    "suspend-then-hibernate.target"
  ];
in
{
  imports = [
    ./macbook-air-6-2-boot.nix
  ];

  # Ref: https://github.com/nateinaction/stableOS/issues/38
  # Broadcom BCM4360 WiFi requires the proprietary broadcom_sta driver, which
  # nixpkgs marks both unfree and insecure (CVE-2019-9501/9502). Scope the
  # exception strictly to broadcom-sta on this hardware module.
  stableos.nixpkgs = {
    allowedUnfreePackages = [ "broadcom-sta" ];
    allowedInsecurePackages = [ "broadcom-sta" ];
  };

  hardware = {
    cpu.intel.updateMicrocode = true;
    # Intel Haswell-ULT (8086:0a26) uses the i965 VA-API driver for hardware
    # video decode.
    graphics.extraPackages = [
      pkgs.intel-vaapi-driver
    ];
  };

  services = {
    mbpfan.enable = true;
    thermald.enable = true;
  };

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
      after = resumeTargets;
      wantedBy = resumeTargets;
      path = sdreaderPath;
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${sdreaderRecover}/bin/macbook-sdreader-recover resume";
      };
    };
  };
}
