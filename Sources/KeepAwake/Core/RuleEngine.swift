import Foundation

/// The single place that decides anything. Every signal reads live `Conditions` fresh —
/// no caching, no debouncing — and drives `AutoSleepBlocker` from them. `ManualKeepAwake`
/// is driven separately, only by explicit user action via `setManual`.
final class RuleEngine {
    let auto = AutoSleepBlocker()
    let manual = ManualKeepAwake()

    private(set) var conditions = Conditions(
        clamshellClosed: false, externalDisplayConnected: false, acPowerConnected: false
    )

    /// The last `Conditions` rendered, so a redundant re-evaluation (e.g. a coalesced or
    /// over-triggered signal) doesn't force a redundant `onChange` — and, in particular,
    /// doesn't force a redundant `LoginItem.isLoaded` process spawn downstream in
    /// `StatusItemController.render`. Comparing `conditions` alone is sufficient: by the
    /// time this is checked, `auto.isActive` has already been synced to
    /// `conditions.autoRuleShouldBeActive` below, so it can never differ across calls
    /// without `conditions` also differing. Starts `nil`, so `reevaluate()`'s first call
    /// always invokes `onChange` if one is set at that point — in practice `onChange` is
    /// still nil during `reconcileOnLaunch()` (assigned afterward, in `AppDelegate`), so
    /// the app's actual first render comes from `StatusItemController.init`'s own direct
    /// `render()` call, not from this gate.
    private var lastRendered: Conditions?

    var onChange: ((Conditions) -> Void)?

    /// Must run once at launch, before the watcher starts, in this order:
    /// 1. Release any `disablesleep` reasons stranded by a crash (`DisableSleep.releaseAll()`
    ///    detects this via its own durable marker, not in-memory state a crash discarded).
    /// 2. If the user had "Keep Awake Now" on, re-apply it from live conditions — the
    ///    confirmed behaviour is that manual auto-restores across a crash/relaunch/reboot.
    /// 3. `reevaluate()` as normal — the auto rule re-derives itself fresh regardless of
    ///    what manual just did.
    func reconcileOnLaunch() {
        DisableSleep.shared.releaseAll()
        if StateStore.wasManualEnabled {
            manual.apply(conditions: SystemState.readNow())
        }
        reevaluate()
    }

    func reevaluate() {
        conditions = SystemState.readNow()
        if conditions.autoRuleShouldBeActive != auto.isActive {
            conditions.autoRuleShouldBeActive ? auto.apply() : auto.revert()
        }
        manual.updateDisplayAssertion(conditions: conditions)

        if conditions != lastRendered {
            lastRendered = conditions
            onChange?(conditions)
        }
    }

    func setManual(_ on: Bool) {
        on ? manual.apply(conditions: conditions) : manual.revert()
        StateStore.markManualEnabled(on)
        onChange?(conditions)
    }

    /// Called from application shutdown — leaves the system exactly as it would be
    /// with the app never having run.
    func shutdown() {
        auto.revert()
        manual.revert()
    }
}
