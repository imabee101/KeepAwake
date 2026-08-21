import IOKit.pwr_mgt

/// Owns the "Keep Awake Now" menu toggle. Purely unprivileged — never touches
/// `disablesleep`. Independent of `AutoSleepBlocker`: flipping this on or off has no
/// effect on the automatic rule, and vice versa.
///
/// Keeps the system running always, but only keeps a display lit while the clamshell
/// is open. With the lid closed the internal panel is off regardless, and forcing an
/// attached external display to stay lit indefinitely would just waste power for no
/// reason — so the display assertion tracks lid state live, independent of the
/// system assertion, which stays held for the whole manual session.
final class ManualKeepAwake {
    private(set) var isActive = false
    private let systemAssertion = SystemAssertion()
    private let displayAssertion = SystemAssertion()

    func apply(clamshellClosed: Bool) {
        guard !isActive else { return }
        systemAssertion.acquire(
            type: kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            name: "KeepAwake: Keep Awake Now (manual)"
        )
        isActive = true
        updateDisplayAssertion(clamshellClosed: clamshellClosed)
    }

    func revert() {
        guard isActive else { return }
        systemAssertion.release()
        displayAssertion.release()
        isActive = false
    }

    /// Called on every `RuleEngine.reevaluate()` while active so the display assertion
    /// follows lid state live, even if the lid is opened or closed partway through a
    /// manual session.
    func updateDisplayAssertion(clamshellClosed: Bool) {
        guard isActive else { return }
        if clamshellClosed {
            displayAssertion.release()
        } else {
            displayAssertion.acquire(
                type: kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                name: "KeepAwake: Keep Awake Now (manual, display)"
            )
        }
    }
}
