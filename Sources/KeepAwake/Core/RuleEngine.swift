import Foundation

/// The single place that decides anything. Every tick reads live `Conditions` fresh —
/// no caching, no debouncing — and drives `AutoSleepBlocker` from them. `ManualKeepAwake`
/// is driven separately, only by explicit user action via `setManual`.
final class RuleEngine {
    let auto = AutoSleepBlocker()
    let manual = ManualKeepAwake()

    private(set) var conditions = Conditions(
        clamshellClosed: false, externalDisplayConnected: false, acPowerConnected: false
    )

    var onChange: ((Conditions) -> Void)?

    /// Must run once at launch, before the timer starts, to recover from a crash that
    /// left `disablesleep` set with no live process tracking it.
    func reconcileOnLaunch() {
        if StateStore.wasDisableSleepApplied {
            PrivilegedRunner.setDisableSleep(false)
            StateStore.markDisableSleepApplied(false)
        }
        reevaluate()
    }

    func reevaluate() {
        conditions = SystemState.readNow()
        if conditions.autoRuleShouldBeActive != auto.isActive {
            conditions.autoRuleShouldBeActive ? auto.apply() : auto.revert()
        }
        manual.updateDisplayAssertion(clamshellClosed: conditions.clamshellClosed)
        onChange?(conditions)
    }

    func setManual(_ on: Bool) {
        on ? manual.apply(clamshellClosed: conditions.clamshellClosed) : manual.revert()
        onChange?(conditions)
    }

    /// Called from application shutdown — leaves the system exactly as it would be
    /// with the app never having run.
    func shutdown() {
        auto.revert()
        manual.revert()
    }
}
