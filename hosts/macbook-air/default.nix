{
  imports = [
    ../../modules
    ../../modules/hardware/macbook-air-6-2.nix
  ];

  networking.hostName = "macbook-air";

  stableos.disk = {
    device = "/dev/sda";
    enableLuks = true;
  };

  boot.initrd.availableKernelModules = [
    "ahci"
    "sd_mod"
    "usb_storage"
    "usbhid"
    "xhci_pci"
  ];
}
