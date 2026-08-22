import Foundation

/// Sole owner of the global `disablesleep` flag (`IOPMrootDomain`'s `SleepDisabled`).
///
/// The flag has exactly one writer. `AutoSleepBlocker` and `ManualKeepAwake` acquire and
/// release a `Reason` instead of calling `PrivilegedRunner.setDisableSleep` directly —
/// nothing else may call `PrivilegedRunner.setDisableSleep` or
/// `StateStore.markDisableSleepApplied`. Without this, two independent callers writing the
/// flag directly would race: with manual on, the auto rule activating and later
/// deactivating (e.g. AC unplugged) would call `setDisableSleep(false)` and silently stop
/// enforcing manual's promise.
///
/// The setter only fires on the empty -> non-empty and non-empty -> empty edges of the
/// reason set, mirroring `SystemAssertion`'s isHeld-guard idiom. `setter`/`verifier`/
/// `markerWrite`/`markerRead` are injected (defaulting to the real system calls) purely so
/// this edge logic is unit-testable without shelling out to `sudo` or touching the real
/// `StateStore` marker file.
final class DisableSleep {
    enum Reason: Hashable {
        case auto
        case manual
    }

    static let shared = DisableSleep()

    /// True only when the most recent transition both reported success from `setter` and
    /// read back the flag as matching what was requested — never trust the sudo exit code
    /// alone. False after any release (nothing should be verified "active" once no reason
    /// holds the flag).
    private(set) var isVerifiedActive = false

    private var reasons: Set<Reason> = []

    private let setter: (Bool) -> Bool
    private let verifier: () -> Bool
    private let markerWrite: (Bool) -> Void
    private let markerRead: () -> Bool

    init(
        setter: @escaping (Bool) -> Bool = PrivilegedRunner.setDisableSleep,
        verifier: @escaping () -> Bool = SystemState.sleepDisabledFlag,
        markerWrite: @escaping (Bool) -> Void = StateStore.markDisableSleepApplied,
        markerRead: @escaping () -> Bool = { StateStore.wasDisableSleepApplied }
    ) {
        self.setter = setter
        self.verifier = verifier
        self.markerWrite = markerWrite
        self.markerRead = markerRead
    }

    /// Adds `reason` to the held set. Only fires `setter(true)` on the empty -> non-empty
    /// edge — a second reason acquired while the flag is already active is a no-op.
    func acquire(_ reason: Reason) {
        guard !reasons.contains(reason) else { return }
        let wasEmpty = reasons.isEmpty
        reasons.insert(reason)
        guard wasEmpty else { return }
        applyEdge(desired: true)
    }

    /// Removes `reason` from the held set. Only fires `setter(false)` on the non-empty ->
    /// empty edge — releasing one reason while another is still held must never clear the
    /// flag out from under it.
    func release(_ reason: Reason) {
        guard reasons.contains(reason) else { return }
        reasons.remove(reason)
        guard reasons.isEmpty else { return }
        applyEdge(desired: false)
    }

    /// Clears every held reason and forces the flag off — used only at launch, to recover
    /// from a crash. A fresh process always starts with an empty in-memory `reasons` set,
    /// so the edge-triggered guard above would otherwise never fire here; `markerRead()`
    /// (the durable `StateStore` marker, which survives a crash) is what actually detects
    /// "a previous process left this set and never cleared it."
    func releaseAll() {
        let hadReasons = !reasons.isEmpty
        reasons.removeAll()
        guard hadReasons || markerRead() else { return }
        applyEdge(desired: false)
    }

    private func applyEdge(desired: Bool) {
        let setterSucceeded = setter(desired)
        markerWrite(desired)
        let readBack = verifier()
        isVerifiedActive = setterSucceeded && desired && (readBack == desired)
    }
}
