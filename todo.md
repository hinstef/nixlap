# TODO

Open items for this config. nixadmin's own roadmap lives in its repo
(`github:hinstef/nixadmin`), not here — this file used to track its phases back
when the module was vendored in `modules/nixos/`.

---

## Simplify application sandbox configuration, then consider a nixadmin UI

Start by experimenting with the existing NixPak configuration and Codex CLI.
Keep ordinary system tools unrestricted and sandbox larger applications through
the central application list in `modules/home-manager/sandboxed-apps.nix`.

- Establish practical shared defaults and per-app presets through actual use.
- Provide simple per-app Nix options for network access, access to the home
  folder, and the launch project, plus explicit read-only and writable folders.
  These are configuration switches for now, not UI controls.
- Default to private app state and limited filesystem access. Make broad home
  access an explicit opt-in, and document how it interacts with private app
  state and sensitive files such as credentials.
- Retain per-app NixPak overrides for permissions the simple options do not cover.
- Later, consider an optional nixadmin application-isolation page using the same
  structured options. Keep declarative Nix configuration as the source of truth,
  with reviewable changes and the existing rebuild flow. Track UI implementation
  in nixadmin's own roadmap once the configuration approach has settled.

---

## Reconsider Konveyor as an optional KDE addition

Deferred 2026-10-30. Keep a working vanilla KDE baseline before reintroducing
[Konveyor](https://github.com/DevL0rd/Konveyor).

- Check for a maintained nixpkgs package or upstream flake before maintaining a
  local package. Any native effect must match the configured KWin version.
- Make it optional and keep a straightforward path back to standard Plasma.
- Revisit laptop defaults: half/two-thirds/full-width columns, small gaps,
  three-finger navigation, and deliberate four-finger window movement.
- Preserve normal two-finger scrolling, middle click, title-bar dragging, edge
  resizing, and mouse usability. Avoid bindings that require optional widgets.
- Test login, logout, shortcuts, touchpad gestures, and monitor changes in a live
  KDE session before enabling it by default; successful builds are insufficient.

The previous local package pinned upstream commit
`63e0037c6fbdbfe27bc8af17c914543b5a779ed0` and was built against KWin 6.8.

---

## Explore Quickshell taskbars on every KDE screen

Deferred 2026-10-30. Aim for COSMIC-like behavior: a taskbar appears on every
connected screen, with one shared list of pinned apps and the same ordering.

The previous Plasma panel automation was removed after its visibility-property
access triggered a login crash in `WorkspaceScripting::Panel::hiding()` on
Plasma 6.8. Keep the normal KDE panels while exploring a replacement.

- Prototype a separate Quickshell process using `Variants`, `Quickshell.screens`,
  and `PanelWindow` for automatic monitor connection/disconnection handling.
- Use one shared model for pinned apps, editable from any screen.
- Verify KWin Wayland support for listing, activating, and minimizing windows
  before committing to a full taskbar implementation.
- Test laptop-only, docked, reconnect, and mixed scaling setups, plus interaction
  with Konveyor if reintroduced. Avoid duplicate panels and keep the existing
  layout recoverable.
- Package the result in Nix and start it only in KDE sessions.

Reference: [Quickshell's per-screen window example](https://quickshell.org/docs/v0.3.0/types/Quickshell/Quickshell/#screens).

---

## Rename nixadmin to numen

Decided 2026-08-13. `nixlap` keeps its name; the agent gets a new one.

The reasoning is the macOS split the project is aiming for: the config repo is
power-user-facing and should say what it is made of, while the agent is meant to
be invisible and should say what it does for you. `nixadmin` names the mechanism
twice (`nix` + `admin`). `numen` — the Latin indwelling presence of a place — is
the ghost-in-the-machine idea without the word, and a presence is felt rather
than seen, which is the whole product thesis.

Checked before deciding: `github.com/hinstef/numen` is free, the `numen` GitHub
org is not, and PyPI `numen` is claimed by a dead one-release placeholder. Only
the last one bites, and only if the daemon is ever published to PyPI — pick a
distribution name like `numen-daemon` then. Two AI-adjacent projects already use
the word; neither owns it. `numend` sidesteps all three if that ever matters.

### Scope

This side is small — 24 occurrences in 7 files: the flake input, the
`services.nixadmin` block in `hosts/laptop/default.nix`, one comment in
`modules/home-manager/default.nix`, and the README section.

The daemon repo is the real work (~583 occurrences, 82 files) and is tracked
there. The parts that need care are the ones that touch a running system, not
the source:

- `services.nixadmin` — a breaking option rename; nixlap is the only consumer
- `/run/nixadmin-helper.sock`, and the `nixadmin` system user and group
- the entry-point names module discovery relies on

Renaming the socket and user means a switch where the old daemon is gone before
the new one is up. Since rebuilds go through that socket, do it from a shell that
does not depend on it.

### Sequencing

Do this with the fresh repo that replaces this one before wider sharing, so the
rename does not become history to carry. Both repos should cut over together —
nixlap pins the daemon by flake input, so a half-done rename does not build.

---

## Hibernation: `suspend-then-hibernate` does not fire

`settings.hibernate` is `true` and the swapfile and resume offset are set, but
closing the lid suspends and then stays suspended past `HibernateDelaySec`.

Current config (`modules/nixos/common.nix`):

```nix
HibernateDelaySec = "45min";
SuspendEstimationSec = "60min";
```

### Likely causes

1. **Spurious wakeups (most likely).** `suspend-then-hibernate` sets an RTC alarm
   and hibernates when it fires. Anything that wakes the machine first — USB,
   network, bluetooth — leaves it awake instead.

   ```bash
   journalctl -b -1 | grep -E "Wake|wake|PM:|suspend|hibernate"
   cat /proc/acpi/wakeup                 # devices allowed to wake the system
   ```

2. **`SuspendEstimationSec` interfering.** If the estimated battery runtime falls
   below this, logind skips suspend and hibernates immediately — the 60min
   threshold may be distorting the battery-based path. Try dropping it to 45min.

### Debugging

```bash
journalctl -b -1 | grep -iE "sleep|suspend|hibernate|rtc|wake"
cat /sys/class/rtc/rtc0/wakealarm      # run right after lid close, before sleep
cat /etc/systemd/sleep.conf.d/*.conf   # confirm the config actually applied
systemctl cat systemd-suspend-then-hibernate.service
```

---

## WiFi associates on 2.4 GHz instead of 5 GHz

The router advertises one SSID on both bands and the laptop settles on 2.4 GHz
(~2437 MHz), so WiFi 6 link rates are never reached.

Options, cheapest first:

- set `band=a` on the connection profile to pin it to 5 GHz
- raise the 5 GHz BSSID's priority rather than hard-pinning, so the 2.4 GHz band
  still works as a fallback out of range

Worth deciding whether this belongs in the repo at all: NetworkManager profiles
are currently imperative, and declaring one here means putting the SSID in a
public repo.
