{ ... }:

{
  # Declarative flatpak management via nix-flatpak.
  services.flatpak = {
    enable = true;

    packages = [
      "com.github.tchx84.Flatseal"
      "org.gimp.GIMP"
      "com.bitwarden.desktop"
    ];

    update.onActivation = true;
    update.auto = {
      enable = true;
      onCalendar = "weekly";
    };
  };
}
