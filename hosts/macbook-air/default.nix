{
  imports = [
    ../common.nix
    ../../modules/profiles/desktop.nix
    ../../modules/hardware/macbook-air-6-2.nix
  ];

  networking.hostName = "macbook-air";

  stableos = {
    timeZone = "America/Chicago";
    locale = "es_US.UTF-8";
    preferredLanguages = [
      "es_US"
      "es"
      "en_US"
      "en"
    ];
    user.name = "ngay";
    disk = {
      # Pin the internal APPLE SSD by stable ID so booting from a USB installer
      # stick alongside the internal USB SD card reader cannot wipe the wrong disk.
      device = "/dev/disk/by-id/ata-APPLE_SSD_SD0128F_132976402814";
      enableLuks = true;
    };
  };

  boot.initrd.availableKernelModules = [
    "ahci"
    "sd_mod"
    "usb_storage"
    "usbhid"
    "xhci_pci"
  ];
}
