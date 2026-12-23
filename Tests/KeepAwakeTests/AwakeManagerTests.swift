import XCTest
@testable import KeepAwake

private final class MockSleepControl: SleepControlling {
    var isSystemSleepDisabled = false
    var isSystemAssertionHeld = false

    var nextSetResult: PrivilegedResult = .success
    var ignoreSetCalls = false
    var setCalls: [Bool] = []
    var sleepDisplayCalls = 0

    func setSystemSleepDisabled(_ disabled: Bool) -> PrivilegedResult {
        setCalls.append(disabled)
        if case .success = nextSetResult, !ignoreSetCalls {
            isSystemSleepDisabled = disabled
        }
        return nextSetResult
    }

    @discardableResult
    func setSystemAssertionHeld(_ held: Bool) -> Bool {
        isSystemAssertionHeld = held
        return true
    }

    func sleepDisplayNow() {
        sleepDisplayCalls += 1
    }
}

private final class InMemoryMarkerStore: MarkerStoring {
    var wasDisableSleepApplied = false

    func setDisableSleepApplied(_ applied: Bool) {
        wasDisableSleepApplied = applied
    }
}

final class AwakeManagerTests: XCTestCase {
    private var now = Date(timeIntervalSince1970: 1_000_000)

    private func makeManager() -> (AwakeManager, MockSleepControl, InMemoryMarkerStore) {
        let control = MockSleepControl()
        let marker = InMemoryMarkerStore()
        let manager = AwakeManager(control: control, marker: marker, clock: { [unowned self] in self.now })
        return (manager, control, marker)
    }

    func testEnableVerifiesSleepDisabledAndHoldsSystemAssertionOnly() {
        let (manager, control, marker) = makeManager()

        manager.enable(duration: .indefinite)

        XCTAssertTrue(manager.desiredAwake)
        XCTAssertEqual(manager.state, .awake)
        XCTAssertTrue(control.isSystemSleepDisabled)
        XCTAssertTrue(control.isSystemAssertionHeld)
        XCTAssertTrue(marker.wasDisableSleepApplied)
        XCTAssertNil(manager.endDate)
    }

    func testDisableClearsSleepDisabledAssertionAndMarker() {
        let (manager, control, marker) = makeManager()

        manager.enable()
        manager.disable()

        XCTAssertFalse(manager.desiredAwake)
        XCTAssertEqual(manager.state, .off)
        XCTAssertFalse(control.isSystemSleepDisabled)
        XCTAssertFalse(control.isSystemAssertionHeld)
        XCTAssertFalse(marker.wasDisableSleepApplied)
    }

    func testEnableReportsErrorWhenSudoFails() {
        let (manager, control, _) = makeManager()
        control.nextSetResult = .failure("sudoers rule missing or invalid — run scripts/install.sh")

        manager.enable()

        XCTAssertEqual(manager.state, .error("sudoers rule missing or invalid — run scripts/install.sh"))
        XCTAssertFalse(control.isSystemSleepDisabled)
        XCTAssertFalse(control.isSystemAssertionHeld)
    }

    func testEnableReportsErrorWhenOSFlagDoesNotChange() {
        let (manager, control, _) = makeManager()
        control.ignoreSetCalls = true

        manager.enable()

        XCTAssertEqual(manager.state, .error("pmset succeeded, but macOS still reports SleepDisabled = 0"))
        XCTAssertFalse(control.isSystemAssertionHeld)
    }

    func testVerifyReappliesWhenOSResetsSleepDisabled() {
        let (manager, control, _) = makeManager()
        manager.enable()

        // Simulate macOS or another tool resetting disablesleep behind our back.
        control.isSystemSleepDisabled = false
        manager.verify()

        XCTAssertTrue(control.isSystemSleepDisabled)
        XCTAssertEqual(manager.state, .awake)
        XCTAssertEqual(control.setCalls, [true, true])
    }

    func testAutoOffTimerDisablesWhenExpired() {
        let (manager, control, marker) = makeManager()
        manager.enable(duration: .minutes30)

        now = now.addingTimeInterval(29 * 60)
        manager.verify()
        XCTAssertEqual(manager.state, .awake)
        XCTAssertTrue(control.isSystemSleepDisabled)

        now = now.addingTimeInterval(60)
        manager.verify()
        XCTAssertEqual(manager.state, .off)
        XCTAssertFalse(control.isSystemSleepDisabled)
        XCTAssertFalse(marker.wasDisableSleepApplied)
    }

    func testReconcileOnLaunchClearsStuckMarker() {
        let (manager, control, marker) = makeManager()
        marker.wasDisableSleepApplied = true
        control.isSystemSleepDisabled = true

        manager.reconcileOnLaunch()

        XCTAssertFalse(control.isSystemSleepDisabled)
        XCTAssertFalse(marker.wasDisableSleepApplied)
        XCTAssertEqual(manager.state, .off)
    }

    func testShutdownAlwaysRestoresNormalSleep() {
        let (manager, control, marker) = makeManager()
        manager.enable()

        manager.shutdown()

        XCTAssertFalse(control.isSystemSleepDisabled)
        XCTAssertFalse(control.isSystemAssertionHeld)
        XCTAssertFalse(marker.wasDisableSleepApplied)
        XCTAssertEqual(manager.state, .off)
    }
}
