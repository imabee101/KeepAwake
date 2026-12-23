# KeepAwake

Simple, honest macOS menu-bar utility that keeps the Mac awake while letting the screen
sleep normally. No clamshell/lid rules, no external-display rules, no AC-power rules.

## Commands

    swift build                     # debug build
    swift build -c release          # release build
    swift test                      # unit tests (AwakeManagerTests)
    scripts/build.sh                # assemble KeepAwake.app (no privileges)
    scripts/install.sh              # install /Applications app, sudoers rule FIRST, then LaunchAgent
    scripts/uninstall.sh            # force-clear disablesleep, remove LaunchAgent + sudoers rule

Verify active state:

    pmset -g | grep -i SleepDisabled    # primary mechanism (1 = sleep disabled)
    pmset -g assertions                 # secondary PreventUserIdleSystemSleep assertion

## File map

- `Sources/KeepAwake/Core/SystemSleep.swift` — `SleepControlling` protocol + `MacOSSleepControl` (`IOPMrootDomain` `SleepDisabled` read, `pmset`, `PreventUserIdleSystemSleep`, `displaysleepnow`).
- `Sources/KeepAwake/Core/AwakeManager.swift` — single source of truth for `desiredAwake`, verified `AwakeState`, auto-off timer, watchdog `verify()`, launch/shutdown reconciliation.
- `Sources/KeepAwake/Core/PrivilegedRunner.swift` — fixed-argv `sudo -n /usr/bin/pmset -a disablesleep 1|0` returning structured error text.
- `Sources/KeepAwake/Core/Assertion.swift` — `IOPMAssertion` wrapper (system sleep only, never display sleep).
- `Sources/KeepAwake/Core/StateStore.swift` — crash-safety marker file (`disablesleep.applied`).
- `Sources/KeepAwake/UI/StatusItemController.swift` — menu-bar icon + simple menu view over `AwakeManager`.
- `Sources/KeepAwake/AppDelegate.swift` — wires `AwakeManager`, wake notification, 30s watchdog, shutdown.
- `Sources/KeepAwake/Support/LoginItem.swift` — `launchctl` load/unload for Launch at Login.
- `Tests/KeepAwakeTests/AwakeManagerTests.swift` — unit tests with mock `SleepControlling`.

## Invariants

- Never acquire `kIOPMAssertionTypePreventUserIdleDisplaySleep` — the screen must always sleep normally.
- Never report `.awake` without verifying `control.isSystemSleepDisabled == true`.
- `StateStore` marks `disablesleep.applied` before `pmset -a disablesleep 1` and clears it only after verifying `disablesleep 0`.
- `scripts/install.sh` must install `/etc/sudoers.d/com.imabee.keepawake` before bootstrapping the LaunchAgent.
- Bundle id / LaunchAgent label / sudoers filename are all `com.imabee.keepawake`.
