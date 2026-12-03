import AnchorCore
import Foundation

@MainActor
final class UserDefaultsHoldStore: HoldStore {
    private let key = "anchor.activePoint"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadActivePoint() -> Coordinate? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Coordinate.self, from: data)
    }

    func saveActivePoint(_ coordinate: Coordinate?) {
        if let coordinate, let data = try? JSONEncoder().encode(coordinate) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
