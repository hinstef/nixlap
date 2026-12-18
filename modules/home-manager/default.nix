{
  lib,
  pkgs,
  settings,
  ...
}:

let
  kiroCrewDesktop = pkgs.callPackage ../../packages/kirocrew-desktop/package.nix { };

  # Remove when the lockfile includes https://github.com/NixOS/nixpkgs/pull/582675.
  # Apply upstream's Linux hash only to the known broken dependency output.
  fixedOpencode = pkgs.opencode.overrideAttrs (
    old:
    lib.optionalAttrs
      (
        pkgs.stdenv.hostPlatform.isLinux
        && old.version == "2.2.5"
        && old.node_modules.outputHash == "sha256-xfOVcw1+waLVNhFDwzOtzxrUSQEogvn88YomydOlhwc="
      )
      {
        node_modules = old.node_modules.overrideAttrs {
          outputHash = "sha256-prx9dX7kUvs/E3zopkaPk5LXh3xJAy5sZeum/W8L7cA=";
        };
      }
  );
in
{
  imports = [
    ./cosmic-settings.nix
    ./sandboxed-apps.nix
  ];

  home.username = settings.username;
  home.homeDirectory = "/home/${settings.username}";

  xdg.dataFile."applications/kirocrew.desktop".source =
    "${kiroCrewDesktop}/share/applications/kirocrew.desktop";

  # Keep Bitwarden available for manual use without launching it at login.
  xdg.configFile."autostart/com.bitwarden.desktop.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Bitwarden
    Hidden=true
  '';

  # nixadmin-apps is deliberately absent: it comes from the nixadmin flake module
  # via environment.systemPackages, and a copy here shadowed it on PATH.
  home.packages = with pkgs; [
    # Desktop apps
    chatgpt
    kiroCrewDesktop
    firefox
    google-chrome
    thunderbird
    signal-desktop
    telegram-desktop
    spotify
    nextcloud-client
    rendercv

    # System tools
    android-tools
    htop
    usbutils
    tree
    openlogi

    # Shell / editors
    gh # GitHub CLI
    vscode
    zellij # terminal multiplexer
    claude-code
    kirocrew
    codex-acp
    fixedOpencode
    beads # bd — git-backed issue tracker

    # Containers & Kubernetes
    podman-desktop
    podman-compose
    kubectl
    k9s
    kubernetes-helm

    # Python
    python3
    uv
    ruff

    # Data
    jq
  ];

  programs.zsh = {
    enable = true;
    oh-my-zsh = {
      enable = true;
      theme = "robbyrussell";
      plugins = [ "git" ];
    };
    plugins = [
      {
        name = "zsh-autosuggestions";
        src = pkgs.zsh-autosuggestions;
        file = "share/zsh-autosuggestions/zsh-autosuggestions.zsh";
      }
      {
        name = "zsh-syntax-highlighting";
        src = pkgs.zsh-syntax-highlighting;
        file = "share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh";
      }
    ];
  };

  programs.git = {
    enable = true;
    settings = {
      user = {
        name = settings.fullName;
        email = settings.email;
      };
      init.defaultBranch = "main";
    };
  };

  programs.home-manager.enable = true;

  # WARNING: Do NOT change this. It is NOT your NixOS version — it controls backward compatibility.
  # See: https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  home.stateVersion = "25.11";
}
