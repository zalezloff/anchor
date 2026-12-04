import XCTest
@testable import AnchorCore

final class HoldControllerTests: HoldTestCase {
    func test_start_success_holdsAndPersists() async {
        await controller.start(p)
        XCTAssertEqual(controller.state, .holding(since: t0))
        XCTAssertEqual(controller.point, p)
        XCTAssertEqual(store.saved, p)
        XCTAssertEqual(engine.setCalls, [p])
    }

    func test_tick_resendsAfterInterval() async {
        await controller.start(p)
        await tick(at: 4)
        XCTAssertEqual(engine.setCalls.count, 1)
        await tick(at: 5)
        XCTAssertEqual(engine.setCalls.count, 2)
        XCTAssertEqual(engine.setCalls.last, p)
    }

    func test_tick_afterLongSuspension_resendsImmediately() async {
        await controller.start(p)
        engine.setResults = [false]
        await tick(at: 600)
        XCTAssertEqual(engine.setCalls.count, 2)
        XCTAssertEqual(controller.state, .reconnecting(since: t0.addingTimeInterval(600), attempt: 1))
    }

    func test_start_failure_goesReconnecting() async {
        engine.setResults = [false]
        await controller.start(p)
        XCTAssertEqual(controller.state, .reconnecting(since: t0, attempt: 1))
        XCTAssertEqual(store.saved, p)
        XCTAssertEqual(controller.point, p)
    }

    func test_start_whileInFlight_lastPointWins() async {
        engine.suspendNextSet = true
        let first = Task { await controller.start(p) }
        while !engine.hasPending { await Task.yield() }
        let second = Task { await controller.start(p2) }
        for _ in 0..<10 { await Task.yield() }
        XCTAssertEqual(engine.setCalls, [p], "second start must not call the engine while one call is in flight")
        engine.releasePending()
        await first.value
        await second.value
        XCTAssertEqual(engine.maxConcurrent, 1)
        XCTAssertEqual(engine.setCalls.last, p2)
        XCTAssertEqual(controller.point, p2)
        XCTAssertEqual(store.saved, p2)
        XCTAssertEqual(controller.state, .holding(since: t0))
    }

    func test_stop_clearsAndForgets() async {
        await controller.start(p)
        await controller.stop()
        XCTAssertEqual(controller.state, .idle)
        XCTAssertNil(controller.point)
        XCTAssertNil(store.saved)
        XCTAssertEqual(engine.clearCalls, 1)
    }

    func test_stop_clearFails_retriesOnTick() async {
        await controller.start(p)
        engine.clearResults = [false, true]
        await controller.stop()
        XCTAssertEqual(controller.state, .idle)
        XCTAssertNil(store.saved)
        XCTAssertEqual(engine.clearCalls, 1)
        await tick(at: 1)
        XCTAssertEqual(engine.clearCalls, 2)
        await tick(at: 2)
        await tick(at: 10)
        XCTAssertEqual(engine.clearCalls, 2)
        XCTAssertEqual(engine.setCalls.count, 1, "idle must not resend")
    }

    func test_stop_whileSetInFlight_doesNotResurrectHold() async {
        engine.suspendNextSet = true
        let starting = Task { await controller.start(p) }
        while !engine.hasPending { await Task.yield() }
        await controller.stop()
        engine.releasePending()
        await starting.value
        XCTAssertEqual(controller.state, .idle)
        XCTAssertNil(store.saved)
        XCTAssertEqual(engine.maxConcurrent, 1, "stop must not clear while a set is in flight")
        await tick(at: 1)
        XCTAssertGreaterThanOrEqual(engine.clearCalls, 1, "a set that landed after stop must be cleared")
        XCTAssertEqual(engine.maxConcurrent, 1)
    }

    func test_restoreIfNeeded_resumesSavedPoint() async {
        store = InMemoryStore(p)
        makeController()
        await controller.restoreIfNeeded()
        XCTAssertEqual(engine.setCalls, [p])
        XCTAssertEqual(controller.state, .holding(since: t0))
    }

    func test_restoreIfNeeded_noSavedPoint_staysIdle() async {
        await controller.restoreIfNeeded()
        XCTAssertEqual(controller.state, .idle)
        XCTAssertTrue(engine.setCalls.isEmpty)
    }

    func test_log_recordsTransitions() async {
        await controller.start(p)
        await controller.stop()
        XCTAssertFalse(log.entries.isEmpty)
        XCTAssertTrue(log.exportText().contains(p.label))
    }

    func test_log_includesEngineErrorReason() async {
        engine.setResults = [false]
        await controller.start(p)
        XCTAssertTrue(log.exportText().contains("fake engine failure"), log.exportText())
    }

    func test_log_includesClearErrorReason() async {
        await controller.start(p)
        engine.clearResults = [false]
        await controller.stop()
        XCTAssertTrue(log.exportText().contains("fake engine failure"), log.exportText())
    }
}
