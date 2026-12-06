import XCTest
@testable import SahiCore

final class BackupNetworkTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func should(backup: String = "Phone", awake: Bool = true, downFor: TimeInterval? = 90,
                        attempts: Int = 0, lastAgo: TimeInterval? = nil) -> Bool {
        BackupNetworkPolicy.shouldSwitch(
            backup: backup, keepingAwake: awake,
            downSince: downFor.map { t0.addingTimeInterval(-$0) },
            attempts: attempts,
            lastAttempt: lastAgo.map { t0.addingTimeInterval(-$0) },
            now: t0
        )
    }

    func testSwitchesAfterAMinuteDown() {
        XCTAssertTrue(should())
    }

    func testWaitsForShortDrops() {
        XCTAssertFalse(should(downFor: 30))
    }

    func testNothingWhenInternetIsUp() {
        XCTAssertFalse(should(downFor: nil))
    }

    func testNothingWithoutABackup() {
        XCTAssertFalse(should(backup: ""))
    }

    func testNothingWhenSahiIsNotKeepingAwake() {
        XCTAssertFalse(should(awake: false))
    }

    func testRetriesOnlyAfterTheGap() {
        XCTAssertFalse(should(downFor: 200, attempts: 1, lastAgo: 30))
        XCTAssertTrue(should(downFor: 300, attempts: 1, lastAgo: 70))
    }

    func testSlowsDownAfterTheFirstTries() {
        XCTAssertFalse(should(downFor: 3600, attempts: 5, lastAgo: 70))
        XCTAssertTrue(should(downFor: 3600, attempts: 5, lastAgo: 190))
    }

    func testNeverGivesUpWhileTheInternetIsDown() {
        XCTAssertTrue(should(downFor: 8 * 3600, attempts: 150, lastAgo: 200))
    }

    func testFindsWiFiDevice() {
        let output = """
        Hardware Port: Ethernet Adapter (en4)
        Device: en4
        Ethernet Address: aa:bb

        Hardware Port: Wi-Fi
        Device: en0
        Ethernet Address: cc:dd
        """
        XCTAssertEqual(WiFiParser.wifiDevice(fromHardwarePorts: output), "en0")
        XCTAssertNil(WiFiParser.wifiDevice(fromHardwarePorts: "Hardware Port: Ethernet\nDevice: en4"))
    }

    func testReadsSavedNetworks() {
        let output = "Preferred networks on en0:\n\tHome 5G\n\tSara's iPhone\n\tHome 5G\n\n"
        XCTAssertEqual(WiFiParser.savedNetworks(fromPreferred: output), ["Home 5G", "Sara's iPhone"])
        XCTAssertEqual(WiFiParser.savedNetworks(fromPreferred: ""), [])
    }
}

final class FailoverTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    func testStartsUp() {
        let f = Failover()
        XCTAssertFalse(f.isDown)
        XCTAssertEqual(f.attempts, 0)
    }

    func testNoTryWhileTheInternetIsUp() {
        var f = Failover()
        XCTAssertFalse(f.shouldTryBackup("Phone", keepingAwake: true, now: t0))
        XCTAssertEqual(f.attempts, 0)
    }

    func testTriesAfterAMinuteAndCountsIt() {
        var f = Failover()
        f.wentDown(now: t0)
        XCTAssertFalse(f.shouldTryBackup("Phone", keepingAwake: true, now: t0.addingTimeInterval(30)))
        XCTAssertTrue(f.shouldTryBackup("Phone", keepingAwake: true, now: t0.addingTimeInterval(61)))
        XCTAssertEqual(f.attempts, 1)
        // The same moment again: the gap between tries has not passed.
        XCTAssertFalse(f.shouldTryBackup("Phone", keepingAwake: true, now: t0.addingTimeInterval(62)))
        XCTAssertTrue(f.shouldTryBackup("Phone", keepingAwake: true, now: t0.addingTimeInterval(125)))
        XCTAssertEqual(f.attempts, 2)
    }

    func testARepeatedDownDoesNotRestartTheOutage() {
        var f = Failover()
        f.wentDown(now: t0)
        XCTAssertTrue(f.shouldTryBackup("Phone", keepingAwake: true, now: t0.addingTimeInterval(61)))
        f.wentDown(now: t0.addingTimeInterval(70))
        XCTAssertEqual(f.downSince, t0)
        XCTAssertEqual(f.attempts, 1)
    }

    func testComingBackReportsTheBackupAndResets() {
        var f = Failover()
        f.wentDown(now: t0)
        _ = f.shouldTryBackup("Phone", keepingAwake: true, now: t0.addingTimeInterval(61))
        f.joinFinished(true)
        XCTAssertTrue(f.cameBack())
        XCTAssertEqual(f, Failover())
    }

    func testComingBackOnItsOwnIsNotTheBackup() {
        var f = Failover()
        f.wentDown(now: t0)
        XCTAssertFalse(f.cameBack())
    }

    func testAFailedJoinIsNotARecovery() {
        var f = Failover()
        f.wentDown(now: t0)
        _ = f.shouldTryBackup("Phone", keepingAwake: true, now: t0.addingTimeInterval(61))
        f.joinFinished(false)
        XCTAssertFalse(f.cameBack())
    }

    func testALateJoinResultIsIgnored() {
        var f = Failover()
        f.wentDown(now: t0)
        _ = f.cameBack()
        f.joinFinished(true)
        XCTAssertFalse(f.joinedBackup)
        f.wentDown(now: t0.addingTimeInterval(500))
        XCTAssertFalse(f.cameBack())
    }
}
