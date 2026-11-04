# Evaluation fixture only. These devices do not describe a deployable machine.
{ ... }:
{
  nixpkgs.hostPlatform = "x86_64-linux";
  fileSystems."/" = {
    device = "/dev/disk/by-label/ci-root";
    fsType = "btrfs";
  };
  fileSystems."/boot" = {
    device = "/dev/disk/by-label/ci-boot";
    fsType = "vfat";
  };
  boot.initrd.luks.devices.cryptroot.device = "/dev/disk/by-label/ci-encrypted";
}
