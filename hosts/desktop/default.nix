{
  imports = [
    ../../modules
  ];

  networking.hostName = "desktop";

  stableos.disk = {
    device = "/dev/nvme0n1";
    enableLuks = true;
  };

  boot.initrd.availableKernelModules = [
    "ahci"
    "nvme"
    "sd_mod"
    "usb_storage"
    "usbhid"
    "xhci_pci"
  ];
}
