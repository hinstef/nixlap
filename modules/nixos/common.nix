{
  pkgs,
  lib,
  settings,
  ...
}:

let
  # What the lid and the power key do. Hibernating without a swapfile just fails,
  # so this falls back to plain suspend unless settings.hibernate is set.
  sleepAction = if settings.hibernate then "suspend-then-hibernate" else "suspend";
in
{
  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # Enable flakes
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Garbage collection
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10; # Prevent /boot from filling up
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernelPackages = pkgs.linuxPackages_zen;
  boot.kernelParams = [
    "amd_pstate=active"
  ]
  ++ lib.optionals settings.hibernate [ "resume_offset=${settings.resumeOffset}" ];
  boot.resumeDevice = lib.mkIf settings.hibernate settings.resumeDevice;

  boot.plymouth.enable = true;

  hardware.enableAllFirmware = true;

  # TPM unlock for LUKS — to set up, run:
  # sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=0+2 /dev/disk/by-uuid/<YOUR-LUKS-UUID>
  # Find your UUID with: blkid | grep crypto_LUKS
  boot.initrd.luks.devices."cryptroot".crypttabExtraOpts = [ "tpm2-device=auto" ];

  services.btrfs.autoScrub = {
    enable = true;
    interval = "weekly";
    fileSystems = [ "/" ];
  };

  services.fprintd.enable = true;

  # Let the active desktop session access Logitech receivers and input devices.
  services.udev.packages = [ pkgs.openlogi ];

  security.polkit.enable = true;

  networking.firewall.enable = true;

  # Power management
  powerManagement.enable = true;
  services.power-profiles-daemon.enable = true;

  services.logind.settings.Login = {
    HandlePowerKey = sleepAction;
    HandleLidSwitch = sleepAction;
    HandleLidSwitchExternalPower = sleepAction;
    LidSwitchIgnoreInhibited = "yes";
  };

  systemd.sleep.settings.Sleep = lib.mkIf settings.hibernate {
    HibernateDelaySec = "45min";
    SuspendEstimationSec = "60min";
  };

  fonts.packages = with pkgs.nerd-fonts; [ jetbrains-mono ];

  services.tailscale.enable = true;
  services.fwupd.enable = true;

  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      glib
      libsecret
    ];
  };

  # Distributes hardware interrupts across CPU cores, prevents one core from
  # handling all I/O on multi-core AMD systems.
  services.irqbalance.enable = true;

  # NOTE: For hibernation to work, you need a swap partition or swapfile large enough to hold RAM.
  # You also need to set `boot.resumeDevice` and `boot.kernelParams` (resume_offset if using swapfile).

  # Instructions for creating a swapfile on Btrfs:
  # 1. sudo btrfs filesystem mkswapfile --size 16G --uuid clear /swapfile
  #    (This command automatically handles NOCOW and other Btrfs requirements)
  # 2. Add the following to your configuration:
  #    swapDevices = [ { device = "/swapfile"; } ];
  # 3. Find the offset:
  #    sudo btrfs inspect-internal map-swapfile -r /swapfile
  # 4. Set resumeOffset in settings.nix to the value from step 3
  # 5. Set hibernate = true in settings.nix
  # 6. Reboot & test with: sudo systemctl hibernate

  swapDevices = lib.mkIf settings.hibernate [ { device = "/swapfile"; } ];

  # Without these, hibernate = true with the rest of step 1-4 skipped builds and
  # boots perfectly happily — the kernel just gets a bare `resume_offset=`, and
  # the failure only shows up as a machine that cold-boots out of hibernation
  # having lost the session. Fail the build instead.
  assertions = [
    {
      assertion = settings.hibernate -> settings.resumeOffset != "";
      message = ''
        settings.hibernate is true but settings.resumeOffset is empty.
        Create the swapfile first (see the steps in modules/nixos/common.nix),
        then read the offset with:
          sudo btrfs inspect-internal map-swapfile -r /swapfile
      '';
    }
    {
      assertion = settings.hibernate -> settings.resumeDevice != "";
      message = ''
        settings.hibernate is true but settings.resumeDevice is empty.
        It should name the unlocked LUKS device holding the swapfile,
        e.g. "/dev/mapper/cryptroot".
      '';
    }
  ];
}
