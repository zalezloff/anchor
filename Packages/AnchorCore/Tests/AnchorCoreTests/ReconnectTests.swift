import XCTest
@testable import AnchorCore

final class ReconnectTests: HoldTestCase {
    func test_backoff_sequence() {
        XCTAssertEqual((1...8).map(HoldConfig.backoff), [1, 2, 4, 8, 16, 30, 30, 30])
    }

    func test_reconnect_waitsForBackoff() async {
        engine.setResults = [false, false, false]
        await controller.start(p)                       // attempt 1 fails at t0 → next at t0+1
        await tick(at: 0.5)
        XCTAssertEqual(engine.setCalls.count, 1)
        await tick(at: 1)                               // attempt 2 fails → next at t0+3
        XCTAssertEqual(engine.setCalls.count, 2)
        XCTAssertEqual(controller.state, .reconnecting(since: t0, attempt: 2))
        await tick(at: 2.9)
        XCTAssertEqual(engine.setCalls.count, 2)
        await tick(at: 3)
        XCTAssertEqual(engine.setCalls.count, 3)
    }

    func test_reconnect_success_returnsToHolding() async {
        engine.setResults = [false, true]
        await controller.start(p)
        await tick(at: 1)
        XCTAssertEqual(controller.state, .holding(since: t0.addingTimeInterval(1)))
    }

    func test_networkChanged_triggersImmediateAttempt() async {
        engine.setResults = [false, false, false, false]
        await controller.start(p)                       // fail 1, next t0+1
        await tick(at: 1)                               // fail 2, next t0+3
        await tick(at: 3)                               // fail 3, next t0+7
        await tick(at: 7)                               // fail 4, next t0+15
        XCTAssertEqual(controller.state, .reconnecting(since: t0, attempt: 4))
        let before = engine.setCalls.count
        clock.now = t0.addingTimeInterval(8)
        await controller.networkChanged(isCellularOnly: true)
        XCTAssertEqual(engine.setCalls.count, before + 1)
        XCTAssertEqual(controller.state, .holding(since: t0.addingTimeInterval(8)))
    }

    func test_networkChanged_whileHolding_resendsNow() async {
        await controller.start(p)
        clock.now = t0.addingTimeInterval(1)
        await controller.networkChanged(isCellularOnly: false)
        XCTAssertEqual(engine.setCalls.count, 2)
    }

    func test_networkChanged_whenIdle_doesNothing() async {
        await controller.networkChanged(isCellularOnly: true)
        XCTAssertTrue(engine.setCalls.isEmpty)
        XCTAssertEqual(controller.state, .idle)
    }

    func test_dropped_firedOnceAfter60s() async {
        engine.alwaysFailSet = true
        await controller.start(p)
        for s in 1...59 { await tick(at: Double(s)) }
        XCTAssertEqual(events, [])
        await tick(at: 60)
        XCTAssertEqual(events, [.dropped])
        for s in 61...120 { await tick(at: Double(s)) }
        XCTAssertEqual(events, [.dropped])
    }

    func test_restored_notFiredForShortBlip() async {
        engine.setResults = [false, true]
        await controller.start(p)
        await tick(at: 1)
        XCTAssertEqual(events, [])
    }

    func test_restored_firedAfterDropped() async {
        engine.alwaysFailSet = true
        await controller.start(p)
        for s in 1...60 { await tick(at: Double(s)) }
        engine.alwaysFailSet = false
        for s in 61...100 { await tick(at: Double(s)) }
        XCTAssertEqual(events, [.dropped, .restored])
        if case .holding = controller.state {} else { XCTFail("expected holding, got \(controller.state)") }
    }

    func test_cellularHint_afterThreeFailuresOnCellularOnly() async {
        await controller.networkChanged(isCellularOnly: true)
        engine.alwaysFailSet = true
        await controller.start(p)          // fail 1 at t0
        await tick(at: 1)                  // fail 2
        XCTAssertEqual(events, [])
        await tick(at: 3)                  // fail 3
        XCTAssertEqual(events, [.cellularHint])
        await tick(at: 7)                  // fail 4
        await tick(at: 15)                 // fail 5
        XCTAssertEqual(events, [.cellularHint])
    }

    func test_cellularHint_notSentOnWiFi() async {
        await controller.networkChanged(isCellularOnly: false)
        engine.alwaysFailSet = true
        await controller.start(p)
        await tick(at: 1)
        await tick(at: 3)
        await tick(at: 7)
        XCTAssertFalse(events.contains(.cellularHint))
    }
}
