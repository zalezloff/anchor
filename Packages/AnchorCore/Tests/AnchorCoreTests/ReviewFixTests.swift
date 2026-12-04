import XCTest
@testable import AnchorCore

/// Behaviour added after the whole-branch review.
final class ReviewFixTests: HoldTestCase {
    // MARK: Hung engine call (watchdog)

    func test_tick_attemptHangsPastTimeout_marksReconnecting() async {
        await controller.start(p)
        engine.suspendNextSet = true
        let hung = Task { await self.tick(at: 5) }
        while !engine.hasPending { await Task.yield() }
        await tick(at: 19)
        XCTAssertEqual(controller.state, .holding(since: t0))
        await tick(at: 20)
        XCTAssertEqual(controller.state, .reconnecting(since: t0.addingTimeInterval(20), attempt: 1))
        XCTAssertTrue(log.exportText().contains("stuck"), log.exportText())
        engine.releasePending()
        await hung.value
        XCTAssertEqual(controller.state, .holding(since: t0.addingTimeInterval(20)))
    }

    func test_attemptHang_firesDroppedAfter60s() async {
        await controller.start(p)
        engine.suspendNextSet = true
        let hung = Task { await self.tick(at: 5) }
        while !engine.hasPending { await Task.yield() }
        await tick(at: 20)
        await tick(at: 79)
        XCTAssertEqual(events, [])
        await tick(at: 80)
        XCTAssertEqual(events, [.dropped])
        engine.releasePending()
        await hung.value
    }

    // MARK: Moving the hold

    func test_start_whileHolding_newPoint_goesConnectingThenHoldingWithNewSince() async {
        await controller.start(p)
        var states: [HoldState] = []
        controller.onChange = { states.append($0) }
        clock.now = t0.addingTimeInterval(10)
        await controller.start(p2)
        XCTAssertEqual(states, [.connecting, .holding(since: t0.addingTimeInterval(10))])
        XCTAssertEqual(controller.point, p2)
    }

    func test_start_whileHolding_samePoint_staysHolding() async {
        await controller.start(p)
        clock.now = t0.addingTimeInterval(10)
        await controller.start(p)
        XCTAssertEqual(controller.state, .holding(since: t0))
        XCTAssertEqual(engine.setCalls.count, 2)
    }

    func test_observed_oldPointFixRightAfterMove_ignored() async {
        await controller.start(p)
        clock.now = t0.addingTimeInterval(10)
        await controller.start(p2)
        clock.now = t0.addingTimeInterval(11)
        await controller.observed(p, isSimulated: true)
        XCTAssertEqual(controller.state, .holding(since: t0.addingTimeInterval(10)))
        XCTAssertEqual(events, [])
    }

    func test_start_duringLongReconnect_resetsBackoff() async {
        engine.alwaysFailSet = true
        await controller.start(p)
        for s in [1, 3, 7, 15, 31, 61] { await tick(at: Double(s)) }
        XCTAssertEqual(controller.state, .reconnecting(since: t0, attempt: 7))
        clock.now = t0.addingTimeInterval(62)
        await controller.start(p2)
        XCTAssertEqual(controller.state, .reconnecting(since: t0.addingTimeInterval(62), attempt: 1))
        await tick(at: 63)
        XCTAssertEqual(engine.setCalls.last, p2)
        XCTAssertEqual(engine.setCalls.count, 9)
    }

    // MARK: Clears share the one-call-at-a-time rule

    func test_start_whileClearInFlight_setsAfterClear() async {
        await controller.start(p)
        engine.suspendNextClear = true
        let stopping = Task { await controller.stop() }
        while !engine.hasPendingClear { await Task.yield() }
        let starting = Task { await controller.start(p2) }
        for _ in 0..<10 { await Task.yield() }
        XCTAssertEqual(engine.setCalls.count, 1, "no set while a clear is in flight")
        engine.releasePendingClear()
        await stopping.value
        await starting.value
        XCTAssertEqual(engine.maxConcurrent, 1)
        XCTAssertEqual(engine.setCalls.last, p2)
        XCTAssertEqual(controller.state, .holding(since: t0))
    }

    // MARK: Failed release is visible and backs off

    func test_stop_clearFails_exposesPendingAndBacksOff() async {
        await controller.start(p)
        engine.clearResults = [false, false, true]
        await controller.stop()                 // clear 1 fails at t0 → retry at t0+1
        XCTAssertTrue(controller.isClearPending)
        await tick(at: 0.5)
        XCTAssertEqual(engine.clearCalls, 1)
        await tick(at: 1)                       // clear 2 fails → retry at t0+3
        XCTAssertEqual(engine.clearCalls, 2)
        await tick(at: 2.9)
        XCTAssertEqual(engine.clearCalls, 2)
        await tick(at: 3)                       // clear 3 succeeds
        XCTAssertEqual(engine.clearCalls, 3)
        XCTAssertFalse(controller.isClearPending)
    }
}
