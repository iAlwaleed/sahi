import XCTest
@testable import SahiCore

final class DecisionEngineTests: XCTestCase {
    private func snap(battery: Int? = 80, onAC: Bool = false, thermal: ThermalLevel = .nominal) -> PowerSnapshot {
        PowerSnapshot(batteryPercent: battery, onAC: onAC, thermal: thermal, lidClosed: false)
    }

    private func decide(
        enabled: Bool,
        snapshot: PowerSnapshot? = nil,
        settings: SafetySettings = SafetySettings(),
        previous: BlockReason? = nil
    ) -> Outcome {
        DecisionEngine.decide(
            enabled: enabled,
            snapshot: snapshot ?? snap(),
            settings: settings,
            previousBlock: previous
        )
    }

    func testOffNeverHolds() {
        let o = decide(enabled: false)
        XCTAssertFalse(o.keepAwake)
        XCTAssertFalse(o.lidHold)
        XCTAssertNil(o.blocked)
    }

    func testOnHoldsBoth() {
        let o = decide(enabled: true)
        XCTAssertTrue(o.keepAwake)
        XCTAssertTrue(o.lidHold)
    }

    func testLidHoldRespectsSetting() {
        var s = SafetySettings()
        s.lidClosedEnabled = false
        let o = decide(enabled: true, settings: s)
        XCTAssertTrue(o.keepAwake)
        XCTAssertFalse(o.lidHold)
    }

    func testLowBatteryBlocksOnBattery() {
        let o = decide(enabled: true, snapshot: snap(battery: 20))
        XCTAssertEqual(o.blocked, .battery)
        XCTAssertFalse(o.keepAwake)
        XCTAssertFalse(o.lidHold)
    }

    func testLowBatteryIgnoredOnAC() {
        let o = decide(enabled: true, snapshot: snap(battery: 5, onAC: true))
        XCTAssertNil(o.blocked)
        XCTAssertTrue(o.lidHold)
    }

    func testBatteryHysteresis() {
        // Blocked at 20, must climb above 25 before holding again.
        XCTAssertEqual(decide(enabled: true, snapshot: snap(battery: 23), previous: .battery).blocked, .battery)
        XCTAssertEqual(decide(enabled: true, snapshot: snap(battery: 25), previous: .battery).blocked, .battery)
        XCTAssertNil(decide(enabled: true, snapshot: snap(battery: 26), previous: .battery).blocked)
        // Without a previous block, 23 is fine.
        XCTAssertNil(decide(enabled: true, snapshot: snap(battery: 23)).blocked)
    }

    func testBatteryLimitOff() {
        var s = SafetySettings()
        s.minBattery = 0
        XCTAssertNil(decide(enabled: true, snapshot: snap(battery: 1), settings: s).blocked)
        // Even right after a battery stop, switching the limit off resumes at once.
        XCTAssertNil(decide(enabled: true, snapshot: snap(battery: 3), settings: s, previous: .battery).blocked)
    }

    func testHeatBlocks() {
        XCTAssertEqual(decide(enabled: true, snapshot: snap(onAC: true, thermal: .serious)).blocked, .heat)
        XCTAssertEqual(decide(enabled: true, snapshot: snap(onAC: true, thermal: .critical)).blocked, .heat)
        XCTAssertNil(decide(enabled: true, snapshot: snap(onAC: true, thermal: .fair)).blocked)
    }

    func testHeatHysteresisNeedsNominal() {
        XCTAssertEqual(decide(enabled: true, snapshot: snap(thermal: .fair), previous: .heat).blocked, .heat)
        XCTAssertNil(decide(enabled: true, snapshot: snap(thermal: .nominal), previous: .heat).blocked)
    }

    func testHeatGuardCanBeDisabled() {
        var s = SafetySettings()
        s.stopWhenHot = false
        XCTAssertNil(decide(enabled: true, snapshot: snap(thermal: .critical), settings: s).blocked)
    }

    func testChargingOnly() {
        var s = SafetySettings()
        s.chargingOnly = true
        XCTAssertEqual(decide(enabled: true, snapshot: snap(onAC: false), settings: s).blocked, .unplugged)
        XCTAssertNil(decide(enabled: true, snapshot: snap(onAC: true), settings: s).blocked)
    }

    func testDesktopMacWithoutBattery() {
        let o = decide(enabled: true, snapshot: snap(battery: nil, onAC: true))
        XCTAssertNil(o.blocked)
        XCTAssertTrue(o.keepAwake)
    }
}

final class LidPolicyTests: XCTestCase {
    func testLockOnlyWithoutExternalDisplay() {
        XCTAssertTrue(LidPolicy.shouldLockAndDim(externalDisplay: false))
        XCTAssertFalse(LidPolicy.shouldLockAndDim(externalDisplay: true))
    }

    func testSleepNowOnlyWhenClosedAndUndocked() {
        XCTAssertTrue(LidPolicy.shouldSleepNow(lidClosed: true, externalDisplay: false))
        XCTAssertFalse(LidPolicy.shouldSleepNow(lidClosed: false, externalDisplay: false))
        XCTAssertFalse(LidPolicy.shouldSleepNow(lidClosed: true, externalDisplay: true))
    }
}
