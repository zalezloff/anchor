import Foundation

/// Event-driven state machine that keeps one simulated point applied.
///
/// The host app feeds it `tick()` about once a second plus network and
/// location observations; all timing comes from the injected clock, so the
/// whole policy is testable without a device.
@MainActor
public final class HoldController {
    public private(set) var state: HoldState = .idle {
        didSet { if state != oldValue { onChange?(state) } }
    }
    public private(set) var point: Coordinate?
    public var onChange: ((HoldState) -> Void)?
    public var onEvent: ((HoldEvent) -> Void)?
    public var config: HoldConfig
    /// A release failed and is being retried: the phone may still report the fake point.
    public var isClearPending: Bool { needsClear }

    private let engine: LocationSimulating
    private let store: HoldStore
    private let log: HoldLog
    private let now: () -> Date

    private var inFlight = false
    private var pendingPoint: Coordinate?
    private var lastSendAt: Date?
    private var nextAttemptAt: Date?
    private var failures = 0
    private var needsClear = false
    private var isCellularOnly = false
    private var droppedNotified = false
    private var hintSent = false

    public init(
        engine: LocationSimulating,
        store: HoldStore,
        log: HoldLog,
        config: HoldConfig = HoldConfig(),
        now: @escaping () -> Date = Date.init
    ) {
        self.engine = engine
        self.store = store
        self.log = log
        self.config = config
        self.now = now
    }

    // MARK: Commands

    public func start(_ coordinate: Coordinate) async {
        point = coordinate
        store.saveActivePoint(coordinate)
        needsClear = false
        record("hold requested at \(coordinate.label)")
        if inFlight {
            pendingPoint = coordinate
            return
        }
        if case .holding = state {} else { state = .connecting }
        await attempt(coordinate)
    }

    public func stop() async {
        point = nil
        pendingPoint = nil
        store.saveActivePoint(nil)
        state = .idle
        failures = 0
        nextAttemptAt = nil
        droppedNotified = false
        hintSent = false
        record("release requested")
        await clearNow()
    }

    public func restoreIfNeeded() async {
        guard state == .idle, point == nil, let saved = store.loadActivePoint() else { return }
        record("restoring saved point")
        await start(saved)
    }

    // MARK: Inputs

    public func tick() async {
        if needsClear, point == nil, !inFlight {
            await clearNow()
            return
        }
        guard let point, !inFlight else { return }
        let t = now()
        checkDropTimeout(at: t)
        switch state {
        case .holding:
            if let last = lastSendAt, t.timeIntervalSince(last) < config.resendInterval { return }
            await attempt(point)
        case .reconnecting, .lost:
            if let next = nextAttemptAt, t < next { return }
            await attempt(point)
        case .idle, .connecting:
            return
        }
    }

    public func networkChanged(isCellularOnly: Bool) async {
        if self.isCellularOnly != isCellularOnly {
            record("network changed: \(isCellularOnly ? "cellular only" : "wi-fi/other")")
        }
        self.isCellularOnly = isCellularOnly
        guard let point, !inFlight else { return }
        switch state {
        case .holding, .reconnecting, .lost:
            await attempt(point)
        case .idle, .connecting:
            return
        }
    }

    public func observed(_ coordinate: Coordinate, isSimulated: Bool) async {
        guard let point else { return }
        let t = now()
        switch state {
        case .holding(let since):
            if t.timeIntervalSince(since) < config.observationGrace { return }
        case .reconnecting:
            break
        case .idle, .connecting, .lost:
            return
        }
        let distance = coordinate.distance(to: point)
        guard !isSimulated || distance > config.lossDistance else { return }
        state = .lost(since: t)
        record("real location is back (simulated: \(isSimulated), \(Int(distance)) m from point)")
        if !droppedNotified {
            droppedNotified = true
            onEvent?(.dropped)
        }
        nextAttemptAt = nil
        guard !inFlight else { return }
        await attempt(point)
    }

    // MARK: Internals

    private func attempt(_ coordinate: Coordinate) async {
        inFlight = true
        var failure: String?
        do {
            try await engine.set(coordinate)
        } catch {
            failure = error.localizedDescription
        }
        inFlight = false
        lastSendAt = now()

        guard self.point != nil else {
            // Released while the call was in flight: undo whatever landed.
            needsClear = true
            return
        }
        if let pending = pendingPoint {
            pendingPoint = nil
            if pending != coordinate {
                await attempt(pending)
                return
            }
        }
        if let failure { failed(reason: failure) } else { succeeded() }
    }

    private func succeeded() {
        failures = 0
        nextAttemptAt = nil
        hintSent = false
        if case .holding = state { return }
        state = .holding(since: now())
        record("holding \(point?.label ?? "")")
        if droppedNotified {
            droppedNotified = false
            onEvent?(.restored)
        }
    }

    private func failed(reason: String) {
        failures += 1
        let t = now()
        switch state {
        case .reconnecting(let since, _):
            state = .reconnecting(since: since, attempt: failures)
        case .lost:
            break
        default:
            state = .reconnecting(since: t, attempt: failures)
        }
        nextAttemptAt = t.addingTimeInterval(HoldConfig.backoff(attempt: failures))
        record("set failed (attempt \(failures)): \(reason)")
        if isCellularOnly, failures >= 3, !hintSent {
            hintSent = true
            onEvent?(.cellularHint)
        }
        checkDropTimeout(at: t)
    }

    private func checkDropTimeout(at t: Date) {
        guard !droppedNotified, case .reconnecting(let since, _) = state,
              t.timeIntervalSince(since) >= config.dropNotifyAfter else { return }
        droppedNotified = true
        record("still reconnecting after \(Int(config.dropNotifyAfter)) s")
        onEvent?(.dropped)
    }

    private func clearNow() async {
        do {
            try await engine.clear()
            needsClear = false
            record("simulation cleared")
        } catch {
            needsClear = true
            record("clear failed, will retry: \(error.localizedDescription)")
        }
    }

    private func record(_ message: String) {
        log.append(message, at: now())
    }
}
