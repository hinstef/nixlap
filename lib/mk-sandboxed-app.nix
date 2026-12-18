{
  lib,
  pkgs,
  nixpak,
}:

let
  mkNixPak = import "${nixpak}/modules" { inherit lib pkgs; };
in
{
  name,
  package,
  config ? { },
  projectAccess ? false,
  beforeLaunch ? "",
}:

let
  sandbox = mkNixPak {
    config = {
      imports = [
        (
          { sloth, ... }:
          {
            app.package = package;
            flatpak.appId = "org.nixlap.${name}";
            dbus.enable = lib.mkDefault false;
            etc.sslCertificates.enable = lib.mkDefault true;

            bubblewrap = {
              network = lib.mkDefault false;
              clearEnv = lib.mkDefault true;
              newSession = lib.mkDefault true;
              dieWithParent = lib.mkDefault true;
              bind.rw = lib.mkBefore (
                map
                  (directory: [
                    (sloth.mkdir (
                      sloth.concat [
                        sloth.homeDir
                        "/.local/state/nixlap-sandboxes/${name}/${directory}"
                      ]
                    ))
                    (sloth.concat [
                      sloth.homeDir
                      "/${directory}"
                    ])
                  ])
                  [
                    ".config"
                    ".cache"
                    ".local/share"
                    ".local/state"
                  ]
                ++ [
                  [
                    (sloth.mkdir (sloth.concat' sloth.homeDir "/.local/state/nixlap-sandboxes/${name}/tmp"))
                    "/tmp"
                  ]
                  [
                    (sloth.mkdir (sloth.concat' sloth.homeDir "/.local/state/nixlap-sandboxes/${name}/run"))
                    sloth.runtimeDir
                  ]
                ]
              );
              bind.ro = [
                "/etc/passwd"
                "/etc/group"
                "/etc/nsswitch.conf"
                [
                  "${pkgs.bashInteractive}/bin/bash"
                  "/bin/sh"
                ]
              ];
              env = lib.mapAttrs (_: value: lib.mkDefault value) {
                HOME = sloth.homeDir;
                XDG_CONFIG_HOME = sloth.concat' sloth.homeDir "/.config";
                XDG_CACHE_HOME = sloth.concat' sloth.homeDir "/.cache";
                XDG_DATA_HOME = sloth.concat' sloth.homeDir "/.local/share";
                XDG_STATE_HOME = sloth.concat' sloth.homeDir "/.local/state";
                XDG_RUNTIME_DIR = sloth.runtimeDir;
                SHELL = "${pkgs.bashInteractive}/bin/bash";
                PATH = lib.makeBinPath [
                  pkgs.coreutils
                  pkgs.bashInteractive
                ];
                TERM = sloth.envOr "TERM" "xterm-256color";
                LANG = "C.UTF-8";
                SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
                NIX_SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
              };
            };
          }
        )
        config
      ];
    };
  };
  mkLauncher =
    entrypoint:
    pkgs.writeShellApplication {
      name = entrypoint;
      runtimeInputs = [
        pkgs.coreutils
        pkgs.gitMinimal
      ];
      text =
        lib.optionalString projectAccess ''
            project=$(git rev-parse --show-toplevel 2>/dev/null || pwd -P)
            project=$(realpath "$project")
          gitDirectory=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null || printf '%s' "$project")
          gitDirectory=$(realpath "$gitDirectory")
            # An ancestor of HOME would expose all of the user's files.
          for directory in "$project" "$gitDirectory"; do
            if [[ "$directory" == / || "$HOME/" == "$directory/"* ]]; then
              echo "${name}: launch from a project directory, not HOME or one of its parents." >&2
              exit 1
            fi
          done
            export NIXLAP_SANDBOX_PROJECT="$project"
          export NIXLAP_SANDBOX_GIT_DIRECTORY="$gitDirectory"
        ''
        + beforeLaunch
        + ''
          exec ${sandbox.config.env}/bin/${entrypoint} "$@"
        '';
    };
  launcher = mkLauncher name;
in
pkgs.buildEnv {
  name = "sandboxed-${name}";
  paths = [
    (lib.hiPrio launcher)
    sandbox.config.env
  ]
  ++ map (
    entrypoint: lib.hiPrio (mkLauncher (baseNameOf entrypoint))
  ) sandbox.config.app.extraEntrypoints;
  meta = package.meta // {
    mainProgram = name;
  };
  passthru = { inherit sandbox; };
  # Preserve application menu entries and route them through the same launcher.
  postBuild = ''
    # buildEnv can symlink either directory wholesale into another store path.
    for directory in share share/applications; do
      if [[ -L "$out/$directory" ]]; then
        source=$(readlink -f "$out/$directory")
        rm "$out/$directory"
        mkdir -p "$out/$directory"
        cp -rs "$source/." "$out/$directory"
      fi
      if [[ -d "$out/$directory" ]]; then
        chmod u+w "$out/$directory"
      fi
    done
    if [[ -d "$out/share/applications" ]]; then
      applications=$(mktemp -d)
      cp -rP "$out/share/applications/." "$applications"
      rm -rf "$out/share/applications"
      mkdir -p "$out/share"
      mv "$applications" "$out/share/applications"
      for desktop in "$out/share/applications/"*.desktop; do
        if [[ -f "$desktop" ]]; then
          if [[ -L "$desktop" ]]; then
            cp --remove-destination "$(readlink -f "$desktop")" "$desktop"
          fi
          chmod u+w "$desktop"
          substituteInPlace "$desktop" \
            --replace-warn ${lib.getExe sandbox.config.script} ${lib.getExe launcher}
        fi
      done
    fi
  '';
}
