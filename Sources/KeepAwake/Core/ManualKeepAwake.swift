import IOKit.pwr_mgt

/// Owns the "Keep Awake Now" menu toggle. Prevents SYSTEM sleep unconditionally — lid
/// closed, on battery, no external display — via `DisableSleep.acquire(.manual)` (the only
/// mechanism that defeats clamshell/maintenance sleep) plus two assertions as
/// defence-in-depth in case the global flag is ever clobbered by an MDM profile or another
/// tool. Independent of `AutoSleepBlocker`: flipping this on or off has no direct effect on
/// the automatic rule, and vice versa — they only ever meet inside `DisableSleep`'s shared
/// reason set.
///
/// DISPLAY sleep is handled separately: the display assertion tracks
/// `Conditions.manualDisplayShouldStayLit` live (lid open, or an external display
/// attached), independent of the system assertions, which stay held for the whole manual
/// session. A closed lid with no external display has no display worth keeping lit.
final class ManualKeepAwake {
    private(set) var isActive = false
    private let systemAssertion = SystemAssertion()
    private let preventSystemSleepAssertion = SystemAssertion()
    private let displayAssertion = SystemAssertion()
    private let disableSleep: DisableSleep

    init(disableSleep: DisableSleep = .shared) {
        self.disableSleep = disableSleep
    }

    func apply(conditions: Conditions) {
        guard !isActive else { return }
        disableSleep.acquire(.manual)
        systemAssertion.acquire(
            type: kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            name: "KeepAwake: Keep Awake Now (manual)"
        )
        preventSystemSleepAssertion.acquire(
            type: kIOPMAssertionTypePreventSystemSleep as CFString,
            name: "KeepAwake: Keep Awake Now (manual, prevent system sleep)"
        )
        isActive = true
        updateDisplayAssertion(conditions: conditions)
    }

    func revert() {
        guard isActive else { return }
        systemAssertion.release()
        preventSystemSleepAssertion.release()
        displayAssertion.release()
        disableSleep.release(.manual)
        isActive = false
    }

    /// Called on every `RuleEngine.reevaluate()` while active so the display assertion
    /// follows `Conditions.manualDisplayShouldStayLit` live, even if the lid or the
    /// external display changes partway through a manual session.
    func updateDisplayAssertion(conditions: Conditions) {
        guard isActive else { return }
        if conditions.manualDisplayShouldStayLit {
            displayAssertion.acquire(
                type: kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                name: "KeepAwake: Keep Awake Now (manual, display)"
            )
        } else {
            displayAssertion.release()
        }
    }
}
