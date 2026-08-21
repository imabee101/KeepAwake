# KeepAwake

<p align="center">
  <img src="docs/icon.png" width="120" alt="KeepAwake icon">
</p>

<p align="center"><b>Stop your Mac sleeping — with one rule you can read, not a black box.</b></p>

KeepAwake is a menu-bar replacement for Amphetamine. Instead of opaque "smart" triggers,
it runs exactly one automatic rule, always visible in the tray menu:

> **External display connected AND clamshell closed AND AC power connected → don't sleep.**
> Any one of those false → stock macOS behavior, zero interference.

Plus a manual **Keep Awake Now** toggle for on-demand use. It keeps the system running but
only keeps a display lit while the lid is open — close the lid and a display always sleeps
on its own schedule again, never held lit for no reason.

## Why this exists

Plain sleep-prevention APIs — what most "keep awake" tools, including Amphetamine's base
mode, use — don't reliably survive a closed lid. The only mechanism that actually works is
toggling macOS's `disablesleep` flag, which needs root, so KeepAwake installs a sudoers
rule scoped to *exactly* two commands (`pmset -a disablesleep 1` / `... 0`) — nothing else,
ever. See [`Sources/KeepAwake/Core/SleepBlocker.swift`](Sources/KeepAwake/Core/SleepBlocker.swift).

## Install

    git clone https://github.com/imabee101/KeepAwake.git
    cd KeepAwake
    ./scripts/build.sh      # compiles + assembles KeepAwake.app — no privileges needed
    ./scripts/install.sh    # installs to /Applications + LaunchAgent + sudoers rule
                             # (one native admin-auth prompt — run it yourself, not headless)

Requires macOS 13+ and the Xcode command line tools (`swift build`). No Xcode project, no
third-party dependencies, no App Store, no Developer ID — plain Swift Package Manager.

## Using it

Click the tray icon (moon / bolt / cup, depending on state):

| Menu item | Meaning |
|---|---|
| External display / Clamshell / AC power | Live readout of the three raw conditions |
| Automatic rule | Whether the rule is currently active (read-only) |
| Keep Awake Now | Manual on-demand toggle, independent of the automatic rule |
| Launch at Login | Loads/unloads the LaunchAgent |

## How it works

- **`RuleEngine`** re-reads all three conditions fresh every second and drives the rule —
  no caching, no debouncing, nothing implied.
- **`AutoSleepBlocker`** holds `disablesleep=1` (defeats clamshell-close sleep) plus a
  `PreventUserIdleSystemSleep` assertion, visible in `pmset -g assertions`.
- **`StateStore`** marks whenever `disablesleep` is set, *before* the privileged call runs.
  A crash leaves that marker on disk; the next launch clears the flag before doing anything
  else, so a crash can never leave your Mac silently unable to sleep.
- `kill -9` still bypasses that (an OS-level limit) — the LaunchAgent relaunches within
  seconds into the same reconciliation path, and `uninstall.sh` force-clears the flag as a
  hard backstop regardless of believed state.

Full invariants and file map live in [`CLAUDE.md`](CLAUDE.md).

## Verify it's actually working

    pmset -g | grep -i SleepDisabled    # primary mechanism
    pmset -g assertions                 # secondary, process-attributed

## Uninstall

    ./scripts/uninstall.sh    # clears disablesleep, removes the LaunchAgent + sudoers rule
