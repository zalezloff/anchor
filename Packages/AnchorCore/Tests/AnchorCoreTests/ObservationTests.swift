import XCTest
@testable import AnchorCore

final class ObservationTests: HoldTestCase {
    func test_observed_simulatedNearPin_noChange() async {
        await controller.start(p)
        await controller.observed(north(of: p, meters: 30), isSimulated: true)
        XCTAssertEqual(controller.state, .holding(since: t0))
        XCTAssertEqual(events, [])
        XCTAssertEqual(engine.setCalls.count, 1)
    }

    func test_observed_notSimulated_isLostImmediately() async {
        await controller.start(p)
        engine.alwaysFailSet = true
        clock.now = t0.addingTimeInterval(5)
        await controller.observed(p, isSimulated: false)
        XCTAssertEqual(controller.state, .lost(since: t0.addingTimeInterval(5)))
        XCTAssertEqual(events, [.dropped])
        XCTAssertEqual(engine.setCalls.count, 2, "loss must trigger an immediate re-apply")
    }

    func test_observed_farFromPin_isLost() async {
        await controller.start(p)
        engine.alwaysFailSet = true
        clock.now = t0.addingTimeInterval(5)
        await controller.observed(north(of: p, meters: 150), isSimulated: true)
        XCTAssertEqual(controller.state, .lost(since: t0.addingTimeInterval(5)))
        XCTAssertEqual(events, [.dropped])
    }

    func test_observed_whileReconnecting_pointStillSimulated_staysQuiet() async {
        engine.alwaysFailSet = true
        await controller.start(p)
        await controller.observed(p, isSimulated: true)
        XCTAssertEqual(controller.state, .reconnecting(since: t0, attempt: 1))
        XCTAssertEqual(events, [])
    }

    func test_lost_thenSetSucceeds_holdingAndRestored() async {
        await controller.start(p)
        engine.setResults = [false]
        clock.now = t0.addingTimeInterval(5)
        await controller.observed(p, isSimulated: false)   // lost, re-apply fails
        await tick(at: 6)                                   // backoff 1 s → retry succeeds
        XCTAssertEqual(controller.state, .holding(since: t0.addingTimeInterval(6)))
        XCTAssertEqual(events, [.dropped, .restored])
    }

    func test_observed_whenIdle_ignored() async {
        await controller.observed(p, isSimulated: false)
        XCTAssertEqual(controller.state, .idle)
        XCTAssertEqual(events, [])
        XCTAssertTrue(engine.setCalls.isEmpty)
    }

    func test_lost_doesNotDoubleNotifyAfter60s() async {
        await controller.start(p)
        engine.alwaysFailSet = true
        clock.now = t0.addingTimeInterval(5)
        await controller.observed(p, isSimulated: false)
        for s in 6...90 { await tick(at: Double(s)) }
        XCTAssertEqual(events, [.dropped])
    }

    /// CoreLocation can deliver a last real fix right after the point is
    /// applied; that must not be read as a loss.
    func test_observed_realFixWithinGraceAfterApply_ignored() async {
        await controller.start(p)
        clock.now = t0.addingTimeInterval(1)
        await controller.observed(north(of: p, meters: 5_000), isSimulated: false)
        XCTAssertEqual(controller.state, .holding(since: t0))
        XCTAssertEqual(events, [])
    }
}
