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
