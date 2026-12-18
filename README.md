# NixOS Laptop Configuration

[![checks](https://github.com/hinstef/nixlap/actions/workflows/lint.yml/badge.svg)](https://github.com/hinstef/nixlap/actions/workflows/lint.yml)

Flake-based NixOS config for a single laptop.

`flake.nix` and `hosts/laptop/default.nix` are the source of truth for what is
enabled. This file only covers what you cannot read off them.

## nixadmin

This machine is administered by [nixadmin](https://github.com/hinstef/nixadmin) —
a daemon that watches system state, explains it in plain language, and applies
changes to this repo with consent. The two repos complement each other: nixadmin
is the agent, this is the configuration it reads and rebuilds. Its design docs,
including the ones that used to live here in `docs/`, are in that repo.

**It is optional.** Nothing else here depends on it, and the config is a perfectly
ordinary NixOS flake without it. To drop it, remove three things:

- the `nixadmin` input in `flake.nix`
- `inputs.nixadmin.nixosModules.default` from the module list in `flake.nix`
- the `services.nixadmin` block in `hosts/laptop/default.nix`

The [security model](#security-model) covers what it can and cannot do. Short
version: the agent gets no shell and no privilege of its own — it can request a
handful of named operations through a boundary it does not control, and applying
a change needs a human. The design goal is a predictable path for common tasks,
which is a different thing from pointing a model at a root shell.

## Private repo (required)

`settings.nix`, `hardware-configuration.nix` and `secrets/` live in a separate
repo, wired in as the `private` input in `flake.nix`. Copy `settings.nix.example`,
fill it in, and point that input at your own repo.

Put nothing secret in it *unencrypted*. Flake inputs are copied into `/nix/store`
world-readable, so "private on GitHub" is not "secret on the machine". The sops
file is the exception: it is ciphertext, and its plaintext never enters the store.

## Secrets

sops-nix, with `secrets/users.yaml` and `.sops.yaml` in the private repo. The age
key is at `/var/lib/sops-nix/key.txt` (root, `0600`) — outside git and outside the
store. **Back it up**; without it a rebuild cannot decrypt the login password.

The key is root-owned, so editing runs under sudo and the file needs chowning
back afterwards:

```bash
cd <private repo>
mkpasswd -m yescrypt                                                    # new login hash
sudo env SOPS_AGE_KEY_FILE=/var/lib/sops-nix/key.txt sops secrets/users.yaml
sudo chown "$(id -u):$(id -g)" secrets/users.yaml
```

Then `nixos-rebuild switch` to apply it.

Verify before logging out. `users.users.root.hashedPassword = "!"` locks root, so
a bad hash means no login and no sudo — check with `su - <username>` from a shell
you still have open, not by rebooting.

This only works because of `users.mutableUsers = false`. With the NixOS default
(`true`), `hashedPasswordFile` is consulted only for accounts that do not yet
exist in `/etc/shadow`, so on an installed system rotating the secret changes
nothing and reports no error. The trade is that `passwd` no longer sticks —
the sops file is the only way to change the password.

The login-password key must be named `<username>-password`; `modules/nixos/secrets.nix`
derives it from `settings.username` rather than hardcoding it.

The encrypted file is deliberately not in this repo. age is strong enough that
publishing ciphertext is not an immediate problem, but a public repo publishes it
*permanently* — forks, mirrors and archives keep serving a blob long after the
branch it came from is deleted. That would make the password hash's secrecy rest
forever on the age key never leaking. The private repo is the second lock.

## Security model

Worth stating plainly, since this config is public and describes a real machine.

- **Nothing listens.** The firewall is on and no port is opened anywhere in this
  repo. `services.avahi.openFirewall` is explicitly off, which is why network
  printer discovery does not work — see `modules/nixos/printing.nix`.
- **Disk is encrypted, unlock is automatic.** LUKS unlocks via TPM2 bound to
  PCRs 0+2. That trades "attacker with the powered-off laptop needs a passphrase"
  for convenience: an attacker who takes the machine still faces the login
  password, but not a pre-boot secret. Drop the TPM enrollment if that trade is
  wrong for you.
- **`nix-ld` is on.** Arbitrary downloaded dynamic binaries will run. Convenient,
  and a deliberate weakening of the "only Nix-built binaries execute" property.
- **The agent is not given root.** `services.nixadmin` does not hand a model a
  shell. The daemon runs as a *user* service and holds no privilege at all;
  everything privileged goes to a separate root helper over a Unix socket that
  accepts a fixed set of actions — `test`, `switch`, `boot`, `revert`, and a
  `restart` of a systemd unit. The action is an enum, not a command; the unit
  name is checked for well-formedness and refused for the helper's own unit,
  though any valid unit name is otherwise accepted. No shell is involved and no
  argument is interpolated into a command string. `switch` additionally
  requires an explicit human confirmation *and* a `test` that already succeeded
  in the same session, decided on the helper's real exit code rather than on
  what the build output happens to say. Those properties are enforced in code,
  so they hold regardless of what the model does — the point is a predictable
  path for common tasks, not an LLM improvising against a root shell.
- **The residual is the socket's group, not the agent.** That helper socket is
  `root:nixadmin` `0660` and the login user is in that group, so anything already
  running as that user can talk to it directly and bypass the daemon's
  confirmation gate. It is still confined to those actions against a flake
  directory the request cannot redirect — but the flake directory is
  user-writable, so a compromised account can change what a `switch` would
  activate. That is a property of granting the account socket access, not
  something the agent is given, and it is the reason `system.autoUpgrade` was
  removed (below): the same reasoning applied to an unattended timer.

## Build

```bash
nix flake check                                                          # build check, no sudo
sudo nixos-rebuild boot --flake .#$(hostname)                             # use on next boot
```

The flake output is named after `settings.hostname`, so it is whatever you set.
`checks` builds the host's `system.build.toplevel`, so `nix flake check` is a full
build, not just an eval.

Local Git flakes include working-tree edits to tracked files, including
uncommitted edits. New files are invisible until at least `git add -N`.

CI runs formatting, Nix lint, ShellCheck, upgrade-command tests, and evaluation
of both desktop choices. The evaluations use the public dummy private input in
`tests/fixtures/private`, so no credentials or real settings are needed:

```bash
bash scripts/check-desktops.sh
python3 -m unittest discover -s tests -p 'test_*.py'
```

The fixture is for evaluation only; never build or activate it as a real host.
Evaluation catches invalid options and assertions, but desktop startup and
hardware behavior still need testing in a real session.

## Switching desktops

Set `desktop.environment` in `hosts/laptop/default.nix` to `"kde"` or `"cosmic"`,
then rebuild:

```bash
sudo nixos-rebuild boot --flake .#$(hostname)
```

COSMIC uses cosmic-greeter; KDE Plasma uses SDDM and Wayland. The selector enables
only the chosen desktop and login manager. Applications, graphics support, and
touchpad defaults are shared.

Reboot after the build succeeds to start with the selected desktop. `boot`
leaves the current session running; `switch` can interrupt it when changing the
login manager. To switch back, change the same setting and rebuild again.

Proton Mail and Pass use the nixpkgs packages, which repackage Proton's official
applications with Nix's Electron. A small launch override retains XWayland for
the COSMIC rendering workaround. Their versions update with `flake.lock`.

ChatGPT uses nixpkgs' `chatgpt` package, which repackages OpenAI's official
Linux `.deb` with NixOS compatibility fixes. It is available on both desktops
and updates with `flake.lock`.

Kiro Crew's native desktop UI uses the app bundle from the official AppImage,
launched with NixOS Electron and the nixpkgs gateway. It avoids an FHS wrapper:
Crew's owner-token authentication requires host and gateway namespaces to match.
The package lives in `packages/kirocrew-desktop/`. Its version and hash are
pinned there and must be updated together; it does not update with `flake.lock`.
The `kirocrew` CLI and `codex-acp` adapter come from nixpkgs. The application-menu
entry launches the native desktop window, which manages its own local gateway.
Backend selection remains in Crew's user configuration.

Both desktops keep their preferences in your home directory. The Home Manager
COSMIC battery setting stays declared even while using KDE, so switching does
not remove it. Rebuilding does not reset mutable desktop preferences or shared
file associations; NixOS rollback does not restore those files either.

KDE uses standard Plasma with its normal window management and gestures.
SDDM's initial login uses a password so it can also unlock KWallet without
waiting for fingerprint attempts. Plasma's lock screen retains fingerprint
unlock after sleep.
Konveyor and its managed settings have been removed; reconsidering the optional
tiling integration is tracked in `todo.md`.

KDE uses Okular, KDE Partition Manager, and its built-in printer settings.
Papers (Document Viewer), GNOME Disks, and the separate printer settings app
are installed only with COSMIC. KDE's bundled PIM suite (KMail, Kontact,
Merkuro, and Akonadi services) is disabled; shared mail clients remain available.

KDE uses its normal panels. Automatic per-screen panel creation and pin
synchronization were removed after the panel script triggered a Plasma 6.8
crash in `WorkspaceScripting::Panel::hiding()` during login. Existing panels
and pinned apps are preserved. The original layout backup, if present, remains
at `~/.local/state/nixlap-kde-panels/original-appletsrc` (under `$XDG_STATE_HOME`
if set).

## Application sandboxes

`modules/home-manager/sandboxed-apps.nix` contains the central `applications`
attribute set. Each entry selects a Nix package and supplies NixPak configuration
overrides. `lib/mk-sandboxed-app.nix` supplies the shared defaults: private app
configuration, cache, data, temporary files, and runtime sockets, with network,
D-Bus, and display/device access enabled explicitly per app. The Nix store is
available read-only. Applications launched outside this list use their normal
packages.

Codex CLI currently uses the regular `pkgs.codex` package without the outer
NixPak jail. Rebuild and restart Codex for this change to take effect. Its own
approval and command sandbox settings still apply. To restore the outer jail,
set `sandboxCodex = true` in `modules/home-manager/sandboxed-apps.nix`.

When enabled, the Codex sandbox works as follows. Run `codex` from a project
directory. It receives
write access to that Git repository and its Git metadata, including linked
worktrees (or the current directory outside Git),
network access, and the installed command-line tools. Starting it from your home
directory or a parent of it is refused to avoid exposing your entire home.
Its children, including commands such as `ls`, inherit the sandbox.

Each app's persistent state lives under `~/.local/state/nixlap-sandboxes/`.
Codex gets a separate Codex home, seeded once from the existing `auth.json` and
`config.toml`. Later configuration and login changes are separate. Existing
Codex skills and plugins are readable. SSH credentials, browser profiles, the
host session bus, and the Nix daemon socket are outside the default Codex
sandbox. Nix builds, SSH authentication, and other integrations require explicit
additional grants. Codex can access its copied credentials and project files
and has outbound network access.

This entry covers the terminal command. The ChatGPT desktop app uses its own
packaged Codex. Codex's built-in command sandbox also works inside this wrapper.
Menu entries supplied by future apps are preserved by the shared wrapper.

After building the wrapper, run its runtime regression checks with
`python3 tests/check_app_sandbox.py /nix/store/…-sandboxed-codex/bin/codex`.

## Updates are deliberate

There are no unattended NixOS upgrades. `upgrade-system` updates all flake
inputs (including nixpkgs packages such as Proton Mail and Pass) and rebuilds the system.
After a successful `boot` or `switch` rebuild it updates all system and user
Flatpak apps and runtimes, including manually installed apps. Flatpak updates
take effect immediately; `build` mode skips them.
By default it stages the result for the next boot:

```bash
upgrade-system           # update everything and prepare the next boot
upgrade-system switch    # update everything and activate immediately
upgrade-system build     # update everything and build only, without sudo
```

From this checkout, `nix run .#upgrade` is the same command; pass a mode with
`nix run .#upgrade -- build`. Review and commit changes to `flake.lock` after an
update.

For configuration edits without package updates, use `nixos-rebuild boot`
directly. Flatpak apps also retain their weekly update schedule.

When hibernation is enabled, Bitwarden uses its `mlock` memory backend. Its
default secret-memory backend blocks hibernation system-wide while the app is
running ([upstream issue](https://github.com/bitwarden/clients/issues/21661)).
With `mlock`, vault keys can be included in the hibernation image on encrypted
swap. Restart Bitwarden after applying a change to this override.
Bitwarden's login autostart is disabled; it remains available from the app menu.

## Install

A normal NixOS install, except the config expects:

- a LUKS container named `cryptroot` (`modules/nixos/common.nix`)
- Btrfs subvolumes `@`, `@home`, `@nix`, `@log`, mounted with `compress=zstd`
- an EFI system partition at `/boot`

Generate `hardware-configuration.nix` into your private repo, then
`nixos-install --flake .#<hostname>`. Afterwards, to enroll the TPM:

```bash
systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=0+2 /dev/<root-partition>
```

Set `system.stateVersion` and `home.stateVersion` to the release you install from.

## Hardware

AMD-specific: the zen kernel and `amd_pstate=active` in `modules/nixos/common.nix`.
