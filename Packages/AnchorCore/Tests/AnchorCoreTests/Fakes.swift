import XCTest
import Foundation
@testable import AnchorCore

struct FakeError: LocalizedError, Equatable {
    var errorDescription: String? { "fake engine failure" }
}

/// Engine double. Results are consumed in order (default: success). With
/// `suspendNextSet`, the next `set` parks until `releasePending()` — this
/// reproduces the real engine's network latency, which the in-flight
/// guarding depends on.
@MainActor
final class FakeEngine: LocationSimulating {
    var setCalls: [Coordinate] = []
    var clearCalls = 0
    var setResults: [Bool] = []
    var clearResults: [Bool] = []
    var alwaysFailSet = false
    var suspendNextSet = false
    var suspendNextClear = false
    private(set) var inFlight = 0
    private(set) var maxConcurrent = 0
    private var pending: CheckedContinuation<Void, Never>?
    private var pendingClear: CheckedContinuation<Void, Never>?

    var hasPending: Bool { pending != nil }
    var hasPendingClear: Bool { pendingClear != nil }

    func set(_ c: Coordinate) async throws {
        inFlight += 1
        maxConcurrent = max(maxConcurrent, inFlight)
        setCalls.append(c)
        if suspendNextSet {
            suspendNextSet = false
            await withCheckedContinuation { pending = $0 }
        }
        inFlight -= 1
        if alwaysFailSet { throw FakeError() }
        let ok = setResults.isEmpty ? true : setResults.removeFirst()
        if !ok { throw FakeError() }
    }

    func clear() async throws {
        inFlight += 1
        maxConcurrent = max(maxConcurrent, inFlight)
        clearCalls += 1
        if suspendNextClear {
            suspendNextClear = false
            await withCheckedContinuation { pendingClear = $0 }
        }
        inFlight -= 1
        let ok = clearResults.isEmpty ? true : clearResults.removeFirst()
        if !ok { throw FakeError() }
    }

    func releasePendingClear() {
        let c = pendingClear
        pendingClear = nil
        c?.resume()
    }

    func releasePending() {
        let c = pending
        pending = nil
        c?.resume()
    }
}

@MainActor
final class InMemoryStore: HoldStore {
    var saved: Coordinate?
    init(_ initial: Coordinate? = nil) { saved = initial }
    func loadActivePoint() -> Coordinate? { saved }
    func saveActivePoint(_ c: Coordinate?) { saved = c }
}

@MainActor
final class TestClock {
    var now = Date(timeIntervalSince1970: 1_000)
    func advance(_ s: TimeInterval) { now = now.addingTimeInterval(s) }
}

/// Point `meters` north of `c`.
func north(of c: Coordinate, meters: Double) -> Coordinate {
    Coordinate(latitude: c.latitude + meters / 111_195.0, longitude: c.longitude)
}

@MainActor
class HoldTestCase: XCTestCase {
    var engine: FakeEngine!
    var store: InMemoryStore!
    var clock: TestClock!
    var log: HoldLog!
    var controller: HoldController!
    var events: [HoldEvent] = []
    let p = Coordinate(latitude: 55.7558, longitude: 37.6173)
    let p2 = Coordinate(latitude: 59.9343, longitude: 30.3351)

    var t0: Date { Date(timeIntervalSince1970: 1_000) }

    override func setUp() async throws {
        engine = FakeEngine()
        store = InMemoryStore()
        makeController()
    }

    func makeController() {
        clock = TestClock()
        log = HoldLog()
        events = []
        let clock = clock!
        controller = HoldController(engine: engine, store: store, log: log, now: { clock.now })
        controller.onEvent = { [weak self] in self?.events.append($0) }
    }

    /// Advance the clock to `t0 + seconds` and tick.
    func tick(at seconds: TimeInterval) async {
        clock.now = t0.addingTimeInterval(seconds)
        await controller.tick()
    }
}
