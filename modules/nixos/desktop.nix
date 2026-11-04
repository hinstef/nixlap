{
  lib,
  pkgs,
  ...
}:

let
  # Keep the COSMIC rendering workaround while using nixpkgs' Proton releases.
  protonApp =
    package:
    package.overrideAttrs (old: {
      postFixup = (old.postFixup or "") + ''
        wrapProgram "$out/bin/${old.meta.mainProgram}" --add-flags "--ozone-platform=x11"
      '';
    });
in
{
  imports = [
    ./cosmic.nix
    ./kde.nix
  ];

  options.desktop.environment = lib.mkOption {
    type = lib.types.enum [
      "cosmic"
      "kde"
    ];
    default = "cosmic";
    description = "Desktop environment and login manager to enable on rebuild.";
  };

  config = {
    # These applications and hardware settings are shared by both desktops.
    environment.systemPackages = [
      (protonApp pkgs.protonmail-desktop)
      (protonApp pkgs.proton-pass)
    ];

    services.protonmail-bridge = {
      enable = true;
      package = pkgs.callPackage ../../packages/protonmail-bridge/package.nix { };
    };

    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    services.libinput.touchpad = {
      naturalScrolling = false;
      scrollMethod = "twofinger";
    };
  };
}
