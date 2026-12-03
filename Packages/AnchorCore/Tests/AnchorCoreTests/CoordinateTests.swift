import XCTest
@testable import AnchorCore

final class CoordinateTests: XCTestCase {
    func test_distance_zeroForSamePoint() {
        let p = Coordinate(latitude: 55.7558, longitude: 37.6173)
        XCTAssertEqual(p.distance(to: p), 0, accuracy: 0.0001)
    }

    func test_distance_moscowToSpb_about634km() {
        let moscow = Coordinate(latitude: 55.7558, longitude: 37.6173)
        let spb = Coordinate(latitude: 59.9343, longitude: 30.3351)
        XCTAssertEqual(moscow.distance(to: spb), 634_000, accuracy: 5_000)
    }

    func test_distance_100mNorth() {
        let a = Coordinate(latitude: 55.0, longitude: 37.0)
        let b = Coordinate(latitude: 55.0 + 100.0 / 111_195.0, longitude: 37.0)
        XCTAssertEqual(a.distance(to: b), 100, accuracy: 1)
    }

    func test_codableRoundTrip() throws {
        let p = Coordinate(latitude: 1.5, longitude: -2.25)
        let data = try JSONEncoder().encode(p)
        XCTAssertEqual(try JSONDecoder().decode(Coordinate.self, from: data), p)
    }
}
