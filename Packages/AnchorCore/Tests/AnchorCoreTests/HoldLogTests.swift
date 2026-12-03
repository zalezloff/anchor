import XCTest
@testable import AnchorCore

final class HoldLogTests: XCTestCase {
    func test_log_dropsOldestBeyondCapacity() {
        let log = HoldLog(capacity: 3)
        for i in 1...5 { log.append("\(i)", at: Date(timeIntervalSince1970: Double(i))) }
        XCTAssertEqual(log.entries.map(\.message), ["3", "4", "5"])
    }

    func test_log_defaultCapacityIs500() {
        let log = HoldLog()
        for i in 1...600 { log.append("\(i)", at: Date(timeIntervalSince1970: Double(i))) }
        XCTAssertEqual(log.entries.count, 500)
        XCTAssertEqual(log.entries.first?.message, "101")
    }

    func test_log_exportFormat() {
        let log = HoldLog()
        log.append("hello", at: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(log.exportText(), "1970-01-01 00:00:00 hello\n")
    }
}
