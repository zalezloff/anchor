import Foundation

/// The device side: something that can inject and clear a simulated location.
@MainActor
public protocol LocationSimulating: AnyObject {
    func set(_ coordinate: Coordinate) async throws
    func clear() async throws
}

/// Persists the point being held so a relaunch can resume it.
@MainActor
public protocol HoldStore: AnyObject {
    func loadActivePoint() -> Coordinate?
    func saveActivePoint(_ coordinate: Coordinate?)
}

public enum HoldState: Equatable, Sendable {
    case idle
    case connecting
    case holding(since: Date)
    /// The connection is down; the point may still be in effect.
    case reconnecting(since: Date, attempt: Int)
    /// The device is confirmed to report a real (non-simulated) location again.
    case lost(since: Date)
}

public enum HoldEvent: Equatable, Sendable {
    case dropped
    case restored
    case cellularHint
}

public struct HoldConfig: Sendable {
    public var resendInterval: TimeInterval = 5
    public var dropNotifyAfter: TimeInterval = 60
    public var lossDistance: Double = 100
    /// Observations this soon after the point was applied are ignored:
    /// CoreLocation may still hand over its last real fix.
    public var observationGrace: TimeInterval = 3
    /// An engine call running longer than this is reported as stuck.
    public var attemptTimeout: TimeInterval = 15

    public init() {}

    /// Seconds to wait after the given failed attempt: 1, 2, 4, 8, 16, then 30.
    public static func backoff(attempt: Int) -> TimeInterval {
        let n = max(1, attempt)
        guard n < 6 else { return 30 }
        return min(30, pow(2, Double(n - 1)))
    }
}
