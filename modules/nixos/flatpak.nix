{ lib, settings, ... }:

{
  # Declarative flatpak management via nix-flatpak.
  services.flatpak = {
    enable = true;

    packages = [
      "com.github.tchx84.Flatseal"
      "org.gimp.GIMP"
      "com.bitwarden.desktop"
    ];

    # Bitwarden's secretmem backend disables hibernation kernel-wide.
    # mlock permits it; vault keys may enter the encrypted hibernation image.
    overrides.settings."com.bitwarden.desktop".Environment = lib.mkIf settings.hibernate {
      SECURE_KEY_CONTAINER_BACKEND = "mlock";
    };

    update.onActivation = true;
    update.auto = {
      enable = true;
      onCalendar = "weekly";
    };
  };
}
