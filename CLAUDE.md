# KeepAwake

Menu-bar macOS utility replacing Amphetamine. One explicit automatic rule: external
display connected + clamshell closed + AC power connected → prevent sleep. Any one
false → stock macOS behavior, no interference. Plus a manual "Keep Awake Now" toggle.

## Commands

    swift build                     # debug build, verify compiles
    swift build -c release          # release build
    scripts/build.sh                # assemble KeepAwake.app (no privileges)
    scripts/install.sh              # install to /Applications, LaunchAgent, sudoers rule (run yourself — prompts for admin auth)
    scripts/uninstall.sh            # reverse install.sh, clears disablesleep unconditionally

Verify the auto rule is actually engaged:

    pmset -g | grep -i SleepDisabled    # primary mechanism (NOT "disablesleep" — that's the setter flag name)
    pmset -g assertions                 # secondary, shows this process's PreventUserIdleSystemSleep

## File map

- `Sources/KeepAwake/Core/Conditions.swift` — the three raw system reads (clamshell, external display, AC power). Nothing else feeds the rule.
- `Sources/KeepAwake/Core/RuleEngine.swift` — single `reevaluate()`, drives `AutoSleepBlocker` from live `Conditions` every tick.
- `Sources/KeepAwake/Core/SleepBlocker.swift` — the automatic rule's effect: `disablesleep` (privileged) + a `PreventUserIdleSystemSleep` assertion.
- `Sources/KeepAwake/Core/ManualKeepAwake.swift` — "Keep Awake Now" toggle, unprivileged assertions only, independent of the automatic rule.
- `Sources/KeepAwake/Core/PrivilegedRunner.swift` — the only place `sudo` is invoked; fixed argv, never a shell string.
- `Sources/KeepAwake/Core/StateStore.swift` — crash-safety marker for `disablesleep`, reconciled on every launch.
- `Sources/KeepAwake/UI/StatusItemController.swift` — tray icon + menu, pure view over `RuleEngine`.
- `Sources/KeepAwake/AppDelegate.swift` — wires the 1s poll timer, launch/quit reconciliation.
- `Sources/KeepAwake/Support/LoginItem.swift` — `launchctl` load/unload for the "Launch at Login" checkbox (plist itself only written/removed by install/uninstall).
- `scripts/build.sh` / `install.sh` / `uninstall.sh` — see Commands.

## Conventions

Plain Swift Package Manager, AppKit — no Xcode project, no third-party dependencies.

## Invariants and gotchas

- The automatic rule and the manual toggle are two independent blockers with independent lifecycles — never merge them into one boolean. Auto uses `disablesleep`; manual never does.
- `ManualKeepAwake` only keeps a display lit while the clamshell is open — its display assertion tracks lid state live every tick (`updateDisplayAssertion`), separate from the system assertion which stays held for the whole manual session. Forcing an external display to stay lit while the lid is closed is pure waste; don't reintroduce that.
- `RuleEngine.reevaluate()` always re-reads all three conditions fresh from the OS every tick (1s `Timer` in `AppDelegate`) — no caching, no debouncing. If you're tempted to add either, don't; that's exactly the "implied" behavior this app exists to avoid.
- `disablesleep` (`IOPMrootDomain`'s `SleepDisabled`) is global and survives a crash of this app — it is NOT tied to process lifetime like an `IOPMAssertion`. `StateStore` + `RuleEngine.reconcileOnLaunch()` exist specifically to detect and clear a stuck flag left by a crash. Never remove this reconciliation.
- `kill -9` bypasses all crash-safety (OS-level limit, not fixable in-process). The LaunchAgent's `KeepAlive.SuccessfulExit=false` relaunches it near-instantly into reconciliation; `uninstall.sh`'s `pmset -a disablesleep 0` is the final backstop.
- Bundle id / LaunchAgent label / sudoers filename are all `com.imabee.keepawake` — keep them identical across `Resources/Info.plist`, `scripts/install.sh`, and `Sources/KeepAwake/Support/LoginItem.swift`.
- `scripts/install.sh` and `scripts/uninstall.sh` both trigger a native macOS admin-authentication dialog (sudoers write/remove) — run them yourself in your own terminal, not headlessly.
- `pmset -g`'s display key for the flag is `SleepDisabled`; the setter flag passed to `pmset -a` is `disablesleep`. Different spelling, same thing — don't grep for the wrong one when verifying.
- No code signing beyond ad-hoc (`codesign --sign -`) — this is a personal, non-distributed app; don't add a Developer ID / notarization flow unless distribution changes.
