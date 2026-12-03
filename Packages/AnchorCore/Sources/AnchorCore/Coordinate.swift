import Foundation

/// A WGS-84 point. Kept independent of CoreLocation so the hold logic
/// builds and tests anywhere Foundation does.
public struct Coordinate: Equatable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Great-circle distance in meters (haversine, mean Earth radius).
    public func distance(to other: Coordinate) -> Double {
        let r = 6_371_000.0
        let toRad = Double.pi / 180
        let dLat = (other.latitude - latitude) * toRad
        let dLon = (other.longitude - longitude) * toRad
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(latitude * toRad) * cos(other.latitude * toRad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * atan2(sqrt(a), sqrt(1 - a))
    }

    /// "55.75580, 37.61730" — five decimals (~1 m), for logs and labels.
    public var label: String {
        String(format: "%.5f, %.5f", latitude, longitude)
    }
}
