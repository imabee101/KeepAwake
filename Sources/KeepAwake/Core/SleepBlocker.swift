import IOKit.pwr_mgt

/// Owns the automatic rule's effect on the system. Active exactly when
/// `Conditions.autoRuleShouldBeActive` is true — nothing else turns this on or off.
///
/// Two layers, both applied together:
/// - `disablesleep` via `PrivilegedRunner` — the only mechanism that actually defeats
///   clamshell-close-induced sleep with an external display attached.
/// - a `PreventUserIdleSystemSleep` assertion — belt-and-suspenders, and makes the
///   active state visible in `pmset -g assertions` under this process's name.
final class AutoSleepBlocker {
    private(set) var isActive = false
    private let idleSleepAssertion = SystemAssertion()

    func apply() {
        guard !isActive else { return }
        StateStore.markDisableSleepApplied(true)
        PrivilegedRunner.setDisableSleep(true)
        idleSleepAssertion.acquire(
            type: kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            name: "KeepAwake: clamshell closed + external display + AC power"
        )
        isActive = true
    }

    func revert() {
        guard isActive else { return }
        idleSleepAssertion.release()
        PrivilegedRunner.setDisableSleep(false)
        StateStore.markDisableSleepApplied(false)
        isActive = false
    }
}
