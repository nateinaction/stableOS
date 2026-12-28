{
  config,
  ...
}:
{
  # Shared MacBookAir6,2 kernel drivers and boot quirks used by both the
  # installed hardware module and the custom installer ISO.
  # Ref: https://github.com/nateinaction/stableOS/issues/38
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

  # Broadcom's proprietary wl driver rejects scan MAC randomization with
  # ENFILE (failure 23), breaking NetworkManager scanning.
  networking.networkmanager.wifi.scanRandMacAddress = false;
}
