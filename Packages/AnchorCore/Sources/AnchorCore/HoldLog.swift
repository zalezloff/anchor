import Foundation

public struct LogEntry: Equatable, Sendable {
    public let date: Date
    public let message: String
}

/// Bounded in-memory event log for the hold engine. Never receives pairing data.
public final class HoldLog {
    private let capacity: Int
    public private(set) var entries: [LogEntry] = []

    public init(capacity: Int = 500) {
        self.capacity = max(1, capacity)
    }

    public func append(_ message: String, at date: Date) {
        entries.append(LogEntry(date: date, message: message))
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
    }

    public func exportText() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return entries.map { "\(formatter.string(from: $0.date)) \($0.message)\n" }.joined()
    }
}
