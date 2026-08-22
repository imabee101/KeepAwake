import XCTest
@testable import KeepAwake

/// Truth table for `Conditions.autoRuleShouldBeActive`: only `true, true, true` is active.
/// All 8 combinations of the three booleans are covered — this is the entire rule.
final class ConditionsTests: XCTestCase {
    func testAllEightCombinations() {
        for clamshellClosed in [false, true] {
            for externalDisplayConnected in [false, true] {
                for acPowerConnected in [false, true] {
                    let conditions = Conditions(
                        clamshellClosed: clamshellClosed,
                        externalDisplayConnected: externalDisplayConnected,
                        acPowerConnected: acPowerConnected
                    )
                    let expected = clamshellClosed && externalDisplayConnected && acPowerConnected
                    XCTAssertEqual(
                        conditions.autoRuleShouldBeActive,
                        expected,
                        "clamshellClosed=\(clamshellClosed) externalDisplayConnected=\(externalDisplayConnected) acPowerConnected=\(acPowerConnected)"
                    )
                }
            }
        }
    }

    func testOnlyAllThreeTrueIsActive() {
        let allTrue = Conditions(
            clamshellClosed: true, externalDisplayConnected: true, acPowerConnected: true
        )
        XCTAssertTrue(allTrue.autoRuleShouldBeActive)

        let allFalse = Conditions(
            clamshellClosed: false, externalDisplayConnected: false, acPowerConnected: false
        )
        XCTAssertFalse(allFalse.autoRuleShouldBeActive)
    }
}

/// Truth table for `Conditions.manualDisplayShouldStayLit`: held whenever the lid is open
/// or an external display is connected; released only when the lid is closed AND no
/// external display is connected — there is nothing to keep lit. `acPowerConnected` is
/// irrelevant to this predicate, so it's held fixed at `true` across all four rows.
final class ManualDisplayShouldStayLitTests: XCTestCase {
    func testOpenLidNoExternalDisplayStaysLit() {
        let conditions = Conditions(
            clamshellClosed: false, externalDisplayConnected: false, acPowerConnected: true
        )
        XCTAssertTrue(conditions.manualDisplayShouldStayLit)
    }

    func testOpenLidWithExternalDisplayStaysLit() {
        let conditions = Conditions(
            clamshellClosed: false, externalDisplayConnected: true, acPowerConnected: true
        )
        XCTAssertTrue(conditions.manualDisplayShouldStayLit)
    }

    func testClosedLidWithExternalDisplayStaysLit() {
        let conditions = Conditions(
            clamshellClosed: true, externalDisplayConnected: true, acPowerConnected: true
        )
        XCTAssertTrue(conditions.manualDisplayShouldStayLit)
    }

    func testClosedLidNoExternalDisplayReleases() {
        let conditions = Conditions(
            clamshellClosed: true, externalDisplayConnected: false, acPowerConnected: true
        )
        XCTAssertFalse(conditions.manualDisplayShouldStayLit, "closed lid with no external display has no display worth keeping lit")
    }
}
