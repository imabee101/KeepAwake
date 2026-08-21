import XCTest
@testable import KeepAwake

/// Covers the render gate `RuleEngine.reevaluate()` uses to skip a redundant `onChange`
/// (and, downstream, a redundant `LoginItem.isLoaded` process spawn) when nothing
/// rendering-relevant changed since the last notification: `if conditions != lastRendered`
/// against a `Conditions?` that starts `nil`. `auto.isActive` doesn't need its own field
/// in the gate — `reevaluate()` always syncs it to `conditions.autoRuleShouldBeActive`
/// before this check, so it can never differ across calls without `conditions` also
/// differing.
final class RenderGateTests: XCTestCase {
    private let baseConditions = Conditions(
        clamshellClosed: true, externalDisplayConnected: true, acPowerConnected: true
    )

    // MARK: Identical conditions

    func testIdenticalConditionsAreEqual() {
        let a = baseConditions
        let b = baseConditions
        XCTAssertEqual(a, b, "identical Conditions must not force a re-render")
    }

    // MARK: Each field changed independently

    func testClamshellClosedChangedAloneIsNotEqual() {
        var changed = baseConditions
        changed.clamshellClosed.toggle()
        XCTAssertNotEqual(baseConditions, changed)
    }

    func testExternalDisplayConnectedChangedAloneIsNotEqual() {
        var changed = baseConditions
        changed.externalDisplayConnected.toggle()
        XCTAssertNotEqual(baseConditions, changed)
    }

    func testAcPowerConnectedChangedAloneIsNotEqual() {
        var changed = baseConditions
        changed.acPowerConnected.toggle()
        XCTAssertNotEqual(baseConditions, changed)
    }

    // MARK: Conditions vs. nil lastRendered — the first evaluation always notifies

    func testConditionsAreNotEqualToNilLastRendered() {
        let lastRendered: Conditions? = nil
        XCTAssertNotEqual(baseConditions, lastRendered)
    }

    func testAllFalseDefaultsAreStillNotEqualToNilLastRendered() {
        // RuleEngine's real starting values: Conditions(false, false, false). Even
        // though this matches what a "no signal yet" state might look like, the
        // comparison is against nil, not against a zero-value Conditions — so the very
        // first reevaluate() call must still notify (if onChange is set at that point).
        let lastRendered: Conditions? = nil
        let allFalseConditions = Conditions(
            clamshellClosed: false, externalDisplayConnected: false, acPowerConnected: false
        )
        XCTAssertNotEqual(allFalseConditions, lastRendered)
    }
}
