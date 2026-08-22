# KeepAwake

Menu-bar macOS utility replacing Amphetamine. One explicit automatic rule: external
display connected + clamshell closed + AC power connected → prevent sleep. Any one
false → stock macOS behavior, no interference. Plus a manual "Keep Awake Now" toggle that
prevents system sleep unconditionally (lid closed, on battery, no external display).

Forge: GitHub (imabee101/KeepAwake) via `gh`, not Gitea — this repo's origin is GitHub;
the personal Gitea-only default does not apply here.

## Commands

    swift build                     # debug build, verify compiles
    swift build -c release          # release build
    swift test                      # unit tests (pure logic only — see Invariants)
    scripts/build.sh                # assemble KeepAwake.app (no privileges)
    scripts/install.sh              # install to /Applications, LaunchAgent, sudoers rule (run yourself — prompts for admin auth)
    scripts/uninstall.sh            # reverse install.sh, clears disablesleep unconditionally

Verify the auto rule is actually engaged:

    pmset -g | grep -i SleepDisabled    # primary mechanism (NOT "disablesleep" — that's the setter flag name)
    pmset -g assertions                 # secondary, shows this process's active assertions (PreventUserIdleSystemSleep, PreventSystemSleep, PreventUserIdleDisplaySleep)

## File map

- `Sources/KeepAwake/Core/Conditions.swift` — the three raw system reads (clamshell, external display, AC power). Nothing else feeds the rule.
- `Sources/KeepAwake/Core/ConditionWatcher.swift` — event-driven triggers (AC power, clamshell, display, wake) plus a 60s backstop timer; fires `onSignal` for `AppDelegate` to call `reevaluate()` from.
- `Sources/KeepAwake/Core/RuleEngine.swift` — single `reevaluate()`, drives `AutoSleepBlocker` from live `Conditions` on every signal; gates `onChange` on `Conditions` equality so a redundant signal doesn't force a redundant render.
- `Sources/KeepAwake/Core/SleepBlocker.swift` — the automatic rule's effect: `DisableSleep.acquire(.auto)` + a `PreventUserIdleSystemSleep` assertion.
- `Sources/KeepAwake/Core/ManualKeepAwake.swift` — "Keep Awake Now" toggle: `DisableSleep.acquire(.manual)` + `PreventUserIdleSystemSleep`/`PreventSystemSleep` assertions (system), plus a display assertion that tracks `Conditions.manualDisplayShouldStayLit` live.
- `Sources/KeepAwake/Core/DisableSleep.swift` — sole owner of the global `disablesleep` flag; auto and manual acquire/release it by `Reason`, edge-triggered, verified via read-back.
- `Sources/KeepAwake/Core/PrivilegedRunner.swift` — the only place `sudo` is invoked; fixed argv, never a shell string. Called only from `DisableSleep`.
- `Sources/KeepAwake/Core/StateStore.swift` — two crash-safety markers, reconciled/read on every launch: `disablesleep.applied` (written by `DisableSleep`'s edges) and `manual.enabled` (written by `RuleEngine.setManual`, auto-restores manual across a crash/relaunch/reboot).
- `Sources/KeepAwake/UI/StatusItemController.swift` — tray icon + menu, pure view over `RuleEngine`; `NSMenuDelegate.menuWillOpen` refreshes `LoginItem.isLoaded` when the menu is opened.
- `Sources/KeepAwake/AppDelegate.swift` — wires `ConditionWatcher` to `RuleEngine.reevaluate()`, launch/quit reconciliation.
- `Sources/KeepAwake/Support/LoginItem.swift` — `launchctl` load/unload for the "Launch at Login" checkbox (plist itself only written/removed by install/uninstall).
- `scripts/build.sh` / `install.sh` / `uninstall.sh` — see Commands.

## Conventions

Plain Swift Package Manager, AppKit — no Xcode project, no third-party dependencies.

## Invariants and gotchas

- The automatic rule and the manual toggle are two independent blockers with independent lifecycles — never merge them into one boolean. Both now acquire/release `disablesleep` through the single shared `DisableSleep` owner by `Reason` (`.auto` / `.manual`) — it is the ONLY code path allowed to call `PrivilegedRunner.setDisableSleep`; never call `PrivilegedRunner` directly from `AutoSleepBlocker`/`ManualKeepAwake` again.
- `ManualKeepAwake`'s display assertion (`updateDisplayAssertion`, called on every `reevaluate()`) tracks `Conditions.manualDisplayShouldStayLit` live, separate from the system assertions which stay held for the whole manual session: held whenever the lid is open OR an external display is connected; released (display sleeps normally) only when the lid is closed AND no external display is connected — there's nothing to keep lit in that case.
- `RuleEngine.reevaluate()` always re-reads all three conditions fresh from the OS on every call — no caching, no debouncing. It's triggered by `ConditionWatcher`'s event sources (AC power, clamshell, display reconfiguration, wake-from-sleep) plus a 60s backstop timer, never a 1s poll. If you're tempted to add caching/debouncing inside `reevaluate()`, or to widen the backstop into a real poll, don't; that's exactly the "implied" behavior this app exists to avoid. The only thing gated is the render callback (`Conditions` equality against `lastRendered` in `RuleEngine`), not the condition read.
- `disablesleep` (`IOPMrootDomain`'s `SleepDisabled`) is global and survives a crash of this app — it is NOT tied to process lifetime like an `IOPMAssertion`. `StateStore` + `RuleEngine.reconcileOnLaunch()` exist specifically to detect and clear a stuck flag left by a crash. Never remove this reconciliation.
- `RuleEngine.reconcileOnLaunch()` also re-applies "Keep Awake Now" if `StateStore.wasManualEnabled` — intentional: manual persists and auto-restores across a crash/relaunch/reboot, with no battery cutoff (it will run the battery flat rather than sleep). Confirmed product behavior, not a bug.
- `kill -9` bypasses all crash-safety (OS-level limit, not fixable in-process). The LaunchAgent's `KeepAlive.SuccessfulExit=false` relaunches it near-instantly into reconciliation; `uninstall.sh`'s `pmset -a disablesleep 0` is the final backstop.
- Bundle id / LaunchAgent label / sudoers filename are all `com.imabee.keepawake` — keep them identical across `Resources/Info.plist`, `scripts/install.sh`, and `Sources/KeepAwake/Support/LoginItem.swift`.
- `scripts/install.sh` and `scripts/uninstall.sh` both trigger a native macOS admin-authentication dialog (sudoers write/remove) — run them yourself in your own terminal, not headlessly.
- `pmset -g`'s display key for the flag is `SleepDisabled`; the setter flag passed to `pmset -a` is `disablesleep`. Different spelling, same thing — don't grep for the wrong one when verifying.
- No code signing beyond ad-hoc (`codesign --sign -`) — this is a personal, non-distributed app; don't add a Developer ID / notarization flow unless distribution changes.
