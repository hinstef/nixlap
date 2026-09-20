{
  description = "NixOS Configuration for Laptop";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    nix-flatpak.url = "github:gmodena/nix-flatpak";

    nixadmin.url = "github:hinstef/nixadmin/main";
    nixadmin.inputs.nixpkgs.follows = "nixpkgs";

    # Private repo containing settings.nix and hardware-configuration.nix.
    # Fork or create your own and update this URL before building.
    # See settings.nix.example for the expected contents.
    private = {
      url = "git+ssh://git@github.com/hinstef/nixlap-private";
      flake = false;
    };
  };

  outputs =
    { nixpkgs, private, ... }@inputs:
    let
      userSettings = import "${private}/settings.nix";

      # A settings.nix missing a key fails deep inside a module with a trace that
      # points at nixpkgs rather than at the typo, so check the shape up front
      # and name the file the reader has to go fix.
      requiredSettings = [
        "username"
        "fullName"
        "email"
        "hostname"
        "timezone"
        "locale"
        "hibernate"
      ];
      missingSettings = builtins.filter (k: !(userSettings ? ${k})) requiredSettings;
      checkedSettings =
        if missingSettings == [ ] then
          userSettings
        else
          throw ''
            settings.nix (from the `private` flake input) is missing: ${builtins.concatStringsSep ", " missingSettings}
            See settings.nix.example in this repo for the expected contents.
          '';

      settings = checkedSettings // {
        # Where this checkout lives. services.nixadmin rebuilds from it, and it
        # keeps that path out of the host config. Overridable from settings.nix.
        flakeDir = userSettings.flakeDir or "/home/${userSettings.username}/workspace/nixlap";
      };
      laptop = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs settings; };
        modules = [
          ./hosts/laptop/default.nix
          inputs.home-manager.nixosModules.home-manager
          inputs.sops-nix.nixosModules.sops
          inputs.nix-flatpak.nixosModules.nix-flatpak
          inputs.nixadmin.nixosModules.default
        ];
      };
      system = laptop.pkgs.stdenv.hostPlatform.system;
      pkgs = nixpkgs.legacyPackages.${system};
      updateProtonmail = pkgs.writeShellApplication {
        name = "update-protonmail";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          gitMinimal
          gnused
          jq
          nix
        ];
        text = builtins.readFile ./packages/protonmail-desktop/update.sh;
      };
      updateProtonmailBridge = pkgs.writeShellApplication {
        name = "update-protonmail-bridge";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          gitMinimal
          gnupg
          gnused
          jq
          nix
        ];
        text = builtins.readFile ./packages/protonmail-bridge/update.sh;
      };
    in
    {
      nixosConfigurations.${settings.hostname} = laptop;

      apps.${system} = {
        update-protonmail = {
          type = "app";
          program = "${updateProtonmail}/bin/update-protonmail";
        };
        update-protonmail-bridge = {
          type = "app";
          program = "${updateProtonmailBridge}/bin/update-protonmail-bridge";
        };
        update-and-switch = {
          type = "app";
          program = "${
            pkgs.writeShellApplication {
              name = "update-and-switch";
              runtimeInputs = [
                pkgs.gitMinimal
                updateProtonmail
                updateProtonmailBridge
              ];
              text = ''
                repo_root=${nixpkgs.lib.escapeShellArg settings.flakeDir}
                cd "$repo_root"
                update-protonmail
                update-protonmail-bridge
                exec sudo nixos-rebuild switch --flake "$repo_root#${settings.hostname}"
              '';
            }
          }/bin/update-and-switch";
        };
      };

      # `nix flake check` builds this, so it is a real build and not just an eval.
      # Same derivation nixos-rebuild produces, so a check followed by a switch
      # costs nothing extra — the switch reuses it from the store.
      checks.${system}.toplevel = laptop.config.system.build.toplevel;

      # Makes `nix fmt` work without a devShell or a globally installed nixfmt,
      # and pins which formatter that is — the whole tree is formatted with it.
      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
    };
}
