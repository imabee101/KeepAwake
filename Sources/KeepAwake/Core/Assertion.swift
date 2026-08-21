import IOKit.pwr_mgt

/// Thin wrapper around one `IOPMAssertionCreateWithName` / `IOPMAssertionRelease` pair.
/// Holding an instance means the assertion is live; releasing it (or letting it go out
/// of scope via `release()`) is the only way it goes away.
final class SystemAssertion {
    private var assertionID: IOPMAssertionID = 0
    private var isHeld = false

    @discardableResult
    func acquire(type: CFString, name: String) -> Bool {
        guard !isHeld else { return true }
        let result = IOPMAssertionCreateWithName(
            type, IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &assertionID
        )
        isHeld = (result == kIOReturnSuccess)
        return isHeld
    }

    func release() {
        guard isHeld else { return }
        IOPMAssertionRelease(assertionID)
        isHeld = false
        assertionID = 0
    }
}
