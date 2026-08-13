# NixOS Laptop Configuration

[![lint](https://github.com/hinstef/nixlap/actions/workflows/lint.yml/badge.svg)](https://github.com/hinstef/nixlap/actions/workflows/lint.yml)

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
sudo nixos-rebuild switch --flake .#$(hostname)
```

The flake output is named after `settings.hostname`, so it is whatever you set.
`checks` builds the host's `system.build.toplevel`, so `nix flake check` is a full
build, not just an eval.

Note `nix flake check` and `.#` read the *committed* tree and ignore untracked
files — a new module is invisible to them until at least `git add -N`.

## Updates are deliberate

There is no `system.autoUpgrade`. It was removed on purpose:

- With `upgrade = false` it never touched `flake.lock`, so it could not pull a
  security patch — packages only move on a manual `nix flake update`. Its only
  real job was re-applying local edits overnight, and on most nights it rebuilt
  to the store path that was already current.
- It gave an unattended root job a build of `settings.flakeDir`, a directory the
  login user can write. A NixOS activation script runs as root, so anything able
  to write there — a bad postinstall, a browser exploit, one of the agents that
  edit this repo by design — got root on a timer, unprompted.

Removing it is not a defence against a compromised account: `nixadmin-helper`
still switches on request. It removes the *unattended* path, so root activation
now follows something a human actually started.

To update:

```bash
nix flake update          # move nixpkgs et al; commit the lock
nix flake check           # full build of the new closure
sudo nixos-rebuild switch --flake .#$(hostname)
```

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
