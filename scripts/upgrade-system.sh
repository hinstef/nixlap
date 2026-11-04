#!/usr/bin/env bash
set -euo pipefail

action=${1:-boot}
if [[ $# -gt 1 ]] || [[ "$action" != boot && "$action" != switch && "$action" != build ]]; then
  echo "Usage: upgrade-system [boot|switch|build]" >&2
  exit 2
fi

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"
target="$repo_root#${NIXLAP_HOSTNAME:?The flake app must set NIXLAP_HOSTNAME}"

# Run the Bridge updater through the refreshed flake, not a previously built app.
nix flake update
nix run .#update-protonmail-bridge

if [[ "$action" == build ]]; then
  exec nixos-rebuild build --flake "$target"
fi
sudo nixos-rebuild "$action" --flake "$target"

# Update both installations, including manually installed apps and runtimes.
# User Flatpaks must run as the login user, not root.
sudo flatpak --system update --assumeyes --noninteractive
flatpak --user update --assumeyes --noninteractive
