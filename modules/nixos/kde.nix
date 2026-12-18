{
  config,
  lib,
  pkgs,
  settings,
  ...
}:

{
  config = lib.mkIf (config.desktop.environment == "kde") {
    environment.systemPackages = [ pkgs.previewqt ];

    services.desktopManager.plasma6.enable = true;

    # PowerDevil handles lid and idle sleep in Plasma. SleepMode 3 requests
    # suspend-then-hibernate, using the delay configured in common.nix.
    environment.etc = lib.mkIf settings.hibernate {
      "xdg/powerdevilrc".text =
        lib.concatMapStrings
          (profile: ''
            [${profile}][SuspendAndShutdown]
            SleepMode=3
          '')
          [
            "AC"
            "Battery"
            "LowBattery"
          ];
    };

    # Use the existing mail clients instead of the bundled PIM suite
    # (KMail, Kontact, Merkuro, and their Akonadi services).
    programs.kde-pim.enable = false;
    programs.partition-manager.enable = true;

    security.pam.services = {
      # SDDM delegates authentication to login, whose stack includes fprintd.
      # Use a password-only stack here, preserving fingerprint auth elsewhere.
      sddm.rules.auth.login.modulePath = lib.mkForce "sddm-password";
      sddm-password = {
        fprintAuth = false;
        kwallet.enable = true;
      };
    };

    services.displayManager.sddm = {
      enable = true;
      wayland.enable = true;
    };
  };
}
