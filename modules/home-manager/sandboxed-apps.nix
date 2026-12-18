{
  inputs,
  lib,
  pkgs,
  settings,
  ...
}:

let
  # Use the regular host package; set true to restore the outer NixPak jail.
  sandboxCodex = false;

  mkSandboxedApp = import ../../lib/mk-sandboxed-app.nix {
    inherit lib pkgs;
    inherit (inputs) nixpak;
  };

  # Add applications here. Each config extends the shared sandbox defaults.
  applications = lib.optionalAttrs sandboxCodex {
    codex = {
      package = pkgs.codex;
      projectAccess = true;
      beforeLaunch = ''
        state="$HOME/.local/state/nixlap-sandboxes/codex/codex-home"
        umask 077
        mkdir -p "$state"
        # Keep credentials, configuration, sessions, and daemon sockets separate.
        for file in auth.json config.toml; do
          if [[ -f "$HOME/.codex/$file" ]]; then
            cp --update=none "$HOME/.codex/$file" "$state/$file"
          fi
        done
      '';
      config = { sloth, ... }: {
        app.extraEntrypoints = [
          "/bin/codex-code-mode-host"
          "/bin/logs_client"
        ];
        bubblewrap = {
          network = true;
          bind.rw = [
            (sloth.env "NIXLAP_SANDBOX_PROJECT")
            (sloth.env "NIXLAP_SANDBOX_GIT_DIRECTORY")
            [
              (sloth.concat' sloth.homeDir "/.local/state/nixlap-sandboxes/codex/codex-home")
              (sloth.concat' sloth.homeDir "/.codex")
            ]
          ];
          # Host command-line tools remain usable inside the project sandbox.
          bind.ro = [
            [
              (toString ./codex-AGENTS.md)
              (sloth.concat' sloth.homeDir "/.codex/AGENTS.md")
            ]
            "/run/current-system/sw"
            "/etc/profiles/per-user/${settings.username}"
            (sloth.concat' sloth.homeDir "/.nix-profile")
            (sloth.concat' sloth.homeDir "/.config/git")
            (sloth.concat' sloth.homeDir "/.gitconfig")
            (sloth.concat' sloth.homeDir "/.codex/skills")
            (sloth.concat' sloth.homeDir "/.codex/plugins")
          ];
          env = {
            CODEX_HOME = sloth.concat' sloth.homeDir "/.codex";
            PATH = lib.concatStringsSep ":" [
              (lib.makeBinPath [
                pkgs.bashInteractive
                pkgs.bubblewrap
              ])
              "/run/current-system/sw/bin"
              "/etc/profiles/per-user/${settings.username}/bin"
            ];
          };
        };
      };
    };
  };
in
{
  home.file.".codex/AGENTS.md".source = ./codex-AGENTS.md;

  home.packages =
    lib.optional (!sandboxCodex) pkgs.codex
    ++ lib.mapAttrsToList (name: app: mkSandboxedApp (app // { inherit name; })) applications;
}
