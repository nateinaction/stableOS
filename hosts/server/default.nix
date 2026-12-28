{
  imports = [
    ../common.nix
    ../../modules/profiles/server.nix
  ];

  networking.hostName = "server";

  stableos.disk = {
    device = "/dev/nvme0n1";
    enableLuks = true;
  };

  boot.initrd.availableKernelModules = [
    "ahci"
    "nvme"
    "sd_mod"
    "virtio_blk"
    "virtio_pci"
  ];
}
