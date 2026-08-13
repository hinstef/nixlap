# TODO

Open items for this config. nixadmin's own roadmap lives in its repo
(`github:hinstef/nixadmin`), not here — this file used to track its phases back
when the module was vendored in `modules/nixos/`.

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

---

## Repo hygiene

- `docs/` still describes nixadmin as it looked when it lived in this repo —
  three files, ~650 lines, six references to modules that no longer exist.
  Decide: delete, move to the nixadmin repo, or keep and mark historical.
- No CI. A build check is impossible for anyone else — the `private` input is
  SSH-gated — but a lint-only workflow (`nix fmt --check`, `statix`, `deadnix`)
  needs no eval and would run today.
