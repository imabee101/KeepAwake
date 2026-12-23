import IOKit.pwr_mgt

/// Wrapper around one `IOPMAssertionCreateWithName` / `IOPMAssertionRelease` pair.
/// Only used for `kIOPMAssertionTypePreventUserIdleSystemSleep` so the display
/// is always allowed to sleep on its normal macOS schedule.
final class SystemAssertion {
    private var assertionID: IOPMAssertionID = 0
    private(set) var isHeld = false

    @discardableResult
    func acquire(type: CFString, name: String) -> Bool {
        if isHeld { return true }
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            type,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            name as CFString,
            &id
        )
        if result == kIOReturnSuccess {
            assertionID = id
            isHeld = true
        }
        return isHeld
    }

    func release() {
        guard isHeld else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        isHeld = false
    }

    deinit {
        release()
    }
}
