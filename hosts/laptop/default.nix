{
  pkgs,
  lib,
  config,
  inputs,
  settings,
  ...
}:

{
  imports = [
    "${inputs.private}/hardware-configuration.nix"
    ../../modules/nixos/desktop.nix
    ../../modules/nixos/common.nix
    ../../modules/nixos/flatpak.nix
    ../../modules/nixos/printing.nix
    ../../modules/nixos/secrets.nix
    # The nixadmin module comes from the nixadmin flake input (see flake.nix).
  ];

  # Set to "cosmic" and rebuild to return to COSMIC.
  desktop.environment = "kde";

  services.nixadmin = {
    enable = true;
    user = settings.username;
    flakeDir = settings.flakeDir;
    hostname = settings.hostname;
    defaultChain = "local"; # local chain is proven; remote needs Hermes/API
    local.model = "qwen2.5:3b";
    # Extra modules (system, power, performance, bluetooth, updates, security)
    # discovered via entry points from the nixadmin-extras package.
    extraModules = [ inputs.nixadmin.packages.${pkgs.stdenv.hostPlatform.system}.nixadmin-extras ];
    # remote.model = "claude-sonnet-4-5";
    # remote.base  = "http://localhost:4000";
  };

  networking.hostName = settings.hostname;
  networking.networkmanager.enable = true;

  time.timeZone = settings.timezone;

  i18n.defaultLocale = settings.locale;

  # Required for hashedPasswordFile to mean anything after first boot. With the
  # default (true), update-users-groups.pl only consults the configured hash for
  # accounts missing from /etc/shadow — an existing user keeps whatever is
  # already there, so rotating the sops secret changes nothing and does so
  # silently. See the `# FIXME`-marked lines in that script upstream.
  #
  # The cost is that `passwd` no longer sticks: the password lives in
  # secrets/users.yaml and rotating it means editing that file and switching.
  # That is the intent here anyway — otherwise the sops secret is decorative.
  users.mutableUsers = false;

  users.users.root.hashedPassword = "!";

  users.users.${settings.username} = {
    isNormalUser = true;
    description = settings.fullName;
    extraGroups = [
      "networkmanager"
      "wheel"
      "video"
      "input"
    ];
    shell = pkgs.zsh;
    # Never `hashedPassword` from a nix value — that lands world-readable (0444)
    # in /nix/store via users-groups.json. sops decrypts to /run/secrets-for-users.
    hashedPasswordFile = config.sops.secrets."${settings.username}-password".path;
  };

  # Enable Home Manager
  home-manager = {
    extraSpecialArgs = { inherit inputs settings; };
    users.${settings.username} = import ../../modules/home-manager/default.nix;
    useGlobalPkgs = true;
    useUserPackages = true;
  };

  programs.zsh.enable = true;

  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "upgrade-system";
      runtimeInputs = [ pkgs.nix ];
      text = ''
        exec nix run ${lib.escapeShellArg "${settings.flakeDir}#upgrade"} -- "$@"
      '';
    })
  ];

  # Enable Steam
  programs.steam.enable = true;
  programs.steam.gamescopeSession.enable = true;

  # Enable Podman
  virtualisation.podman.enable = true;

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
    settings = {
      General = {
        # Shows battery charge of connected devices on supported
        Experimental = true;
        # disable for power saving
        FastConnectable = false;
      };
    };
  };

  # WARNING: Do NOT change this. It is NOT your NixOS version — it controls backward compatibility.
  # See: https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  system.stateVersion = "25.11";
}
