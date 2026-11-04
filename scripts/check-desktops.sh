#!/usr/bin/env bash
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

# Evaluate real modules against public dummy settings. Never activate this host.
nix eval --json .#nixosConfigurations.laptop \
  --override-input private "path:$repo_root/tests/fixtures/private" \
  --no-write-lock-file \
  --apply 'system: let
    inspect = desktop: let
      variant = system.extendModules {
        modules = [ ({ lib, ... }: { desktop.environment = lib.mkForce desktop; }) ];
      };
    in variant.config.system.build.toplevel.drvPath;
  in { kde = inspect "kde"; cosmic = inspect "cosmic"; }'
