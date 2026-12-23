# KeepAwake

<p align="center">
  <img src="docs/icon.png" width="120" alt="KeepAwake icon">
</p>

<p align="center"><b>Keep your Mac awake — screen sleeps normally, zero guessing.</b></p>

KeepAwake is a minimal, honest macOS menu-bar utility that keeps your Mac running
(including with the lid closed) while letting the display sleep on its normal schedule.

No lid-open heuristics. No external-display rules. No hidden conditions.

## What it does

- **Keep Mac Awake** — one toggle that sets macOS `disablesleep 1` (via a narrowly-scoped
  sudoers rule) and holds a `PreventUserIdleSystemSleep` assertion. **Never** acquires a
  display-sleep assertion, so your screen always sleeps normally.
- **Keep Awake For...** — optional auto-off timer (Indefinitely, 30m, 1h, 2h, 4h, 8h)
  with a live countdown in the menu.
- **Sleep Display Now** — immediately turns off the screen (`pmset displaysleepnow`)
  without sleeping the Mac.
- **Honest status & verification** — reads macOS's live `SleepDisabled` flag from
  `IOPMrootDomain` after every change. If `pmset` fails or the sudoers rule is missing,
  it shows a warning icon and the real error instead of pretending it's active.
- **Self-healing watchdog** — on wake and every 30s while active, verifies `SleepDisabled`
  is still `1` and re-applies it if anything cleared it.
- **Crash-safe** — writes a marker before setting `disablesleep 1` and resets it on next
  launch if the app ever crashed.

## Install

```bash
git clone https://github.com/imabee101/KeepAwake.git
cd KeepAwake
./scripts/build.sh      # compiles + assembles KeepAwake.app (no privileges)
./scripts/install.sh    # installs to /Applications, sudoers rule, then LaunchAgent
```

Requires macOS 13+ and Xcode Command Line Tools (`swift build`).
`install.sh` installs `/etc/sudoers.d/com.imabee.keepawake` **before** launching the app,
scoped exclusively to:

- `/usr/bin/pmset -a disablesleep 1`
- `/usr/bin/pmset -a disablesleep 0`

## Verify

```bash
pmset -g | grep -i SleepDisabled
pmset -g assertions
```

## Test

```bash
swift test
```

## Uninstall

```bash
./scripts/uninstall.sh
```
