import XCTest
@testable import KeepAwake

/// Regression tests for `DisableSleep`'s edge-triggered ownership of the global
/// `disablesleep` flag. Every setter/verifier/marker is injected — these never shell out to
/// real `sudo pmset` or touch the real `StateStore` marker file on disk.
final class DisableSleepTests: XCTestCase {
    /// Records every `setter` invocation and lets a test control what the injected
    /// verifier/marker report back.
    private final class Recorder {
        private(set) var setCalls: [Bool] = []
        var verifyResult = true

        func makeDisableSleep(markerReadResult: Bool = false) -> DisableSleep {
            DisableSleep(
                setter: { [weak self] enabled in
                    self?.setCalls.append(enabled)
                    return true
                },
                verifier: { [weak self] in self?.verifyResult ?? false },
                markerWrite: { _ in },
                markerRead: { markerReadResult }
            )
        }
    }

    // MARK: acquire / release edges

    func testAcquireOnEmptySetFiresExactlyOneSetTrueCall() {
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.manual)

        XCTAssertEqual(recorder.setCalls, [true])
    }

    func testAcquireSecondReasonWhileAlreadyActiveFiresNoAdditionalCall() {
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.manual)
        disableSleep.acquire(.auto)

        XCTAssertEqual(recorder.setCalls, [true], "acquiring a second reason while the flag is already active must not re-invoke the setter")
    }

    func testReleaseOneReasonWhileAnotherStillHeldFiresNoSetFalseCall() {
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.manual)
        disableSleep.acquire(.auto)
        disableSleep.release(.auto)

        XCTAssertEqual(recorder.setCalls, [true], "releasing one reason while another reason is still held must never clear the flag — this is the exact silent-failure bug being fixed")
    }

    func testReleaseLastReasonFiresExactlyOneSetFalseCall() {
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.manual)
        disableSleep.acquire(.auto)
        disableSleep.release(.auto)
        disableSleep.release(.manual)

        XCTAssertEqual(recorder.setCalls, [true, false])
    }

    func testReleasingAReasonNeverAcquiredIsANoOp() {
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.release(.manual)

        XCTAssertTrue(recorder.setCalls.isEmpty)
    }

    func testReacquiringAnAlreadyHeldReasonIsANoOp() {
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.auto)
        disableSleep.acquire(.auto)

        XCTAssertEqual(recorder.setCalls, [true])
    }

    // MARK: isVerifiedActive

    func testReadBackMismatchLeavesIsVerifiedActiveFalse() {
        let recorder = Recorder()
        recorder.verifyResult = false // sudo exits 0, but the flag doesn't actually read back as set
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.manual)

        XCTAssertFalse(disableSleep.isVerifiedActive, "a read-back mismatch must never be trusted as verified, even with a zero sudo exit")
    }

    func testSetterFailureLeavesIsVerifiedActiveFalse() {
        let disableSleep = DisableSleep(
            setter: { _ in false }, // simulates a non-zero sudo exit
            verifier: { true },
            markerWrite: { _ in },
            markerRead: { false }
        )

        disableSleep.acquire(.manual)

        XCTAssertFalse(disableSleep.isVerifiedActive, "a non-zero sudo exit must never be rescued by a lucky read-back")
    }

    func testSuccessfulAcquireWithMatchingReadBackIsVerifiedActive() {
        let recorder = Recorder()
        recorder.verifyResult = true
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.manual)

        XCTAssertTrue(disableSleep.isVerifiedActive)
    }

    func testReleaseLeavesIsVerifiedActiveFalse() {
        let recorder = Recorder()
        recorder.verifyResult = true
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.manual)
        disableSleep.release(.manual)

        XCTAssertFalse(disableSleep.isVerifiedActive, "nothing is verified active once no reason holds the flag")
    }

    // MARK: releaseAll — the launch-time crash-recovery path

    func testReleaseAllWithNoInMemoryReasonsButMarkerSetStillClearsTheFlag() {
        // The launch-time crash-recovery case: a fresh process has an empty in-memory
        // Set<Reason>, but the durable marker says a previous process left the flag set.
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep(markerReadResult: true)

        disableSleep.releaseAll()

        XCTAssertEqual(recorder.setCalls, [false], "releaseAll must clear a flag stranded by a crash even with no reasons held in memory")
    }

    func testReleaseAllWithNoInMemoryReasonsAndNoMarkerDoesNothing() {
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep(markerReadResult: false)

        disableSleep.releaseAll()

        XCTAssertTrue(recorder.setCalls.isEmpty, "releaseAll must not touch the setter when nothing was ever applied")
    }

    func testReleaseAllWithHeldReasonsClearsTheFlagAndTheReasonSet() {
        let recorder = Recorder()
        let disableSleep = recorder.makeDisableSleep()

        disableSleep.acquire(.manual)
        disableSleep.acquire(.auto)
        disableSleep.releaseAll()

        XCTAssertEqual(recorder.setCalls, [true, false])

        // The reason set was actually cleared, not just the flag: re-acquiring a single
        // reason now must fire the setter again from a clean empty -> non-empty edge.
        disableSleep.acquire(.auto)
        XCTAssertEqual(recorder.setCalls, [true, false, true])
    }
}
