{
  config,
  lib,
  pkgs,
  ...
}:

{
  config = lib.mkIf (config.desktop.environment == "cosmic") {
    environment.systemPackages = with pkgs; [
      cosmic-files
      gnome-disk-utility
      papers
    ];

    # COSMIC has no printer settings panel yet.
    programs.system-config-printer.enable = true;

    services.desktopManager.cosmic.enable = true;
    services.displayManager.cosmic-greeter.enable = true;

    security.pam.services.cosmic-greeter.rules.auth.fprintd.args = [ "max-tries=3" ];

    services.system76-scheduler.enable = true;

    # Backtraces for the recurring cosmic-panel exit-101 panics; only emits on crash.
    environment.sessionVariables.RUST_BACKTRACE = "1";
  };
}
