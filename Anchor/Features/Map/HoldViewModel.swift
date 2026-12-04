import AnchorCore
import CoreLocation
import Foundation
import NetworkExtension
import UIKit

extension Coordinate {
    init(_ c: CLLocationCoordinate2D) {
        self.init(latitude: c.latitude, longitude: c.longitude)
    }

    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// App-side owner of the hold: wires `HoldController` to the idevice engine,
/// a 1 s ticker, network changes, CoreLocation fixes, background keep-alive
/// and notifications. Also keeps favorites/recents for the map.
@MainActor
final class HoldViewModel: ObservableObject {
    @Published private(set) var state: HoldState = .idle
    @Published private(set) var heldPoint: CLLocationCoordinate2D?
    @Published var pin: CLLocationCoordinate2D?
    @Published var mapStyleIndex: Int = 0
    @Published var lastError: String?
    /// "Вернуть реальную" was pressed but clearing has not succeeded yet.
    @Published private(set) var releasePending = false
    @Published var favorites: [SavedPlace] = []
    @Published var recents: [SavedPlace] = []
    @Published var resendInterval: TimeInterval {
        didSet {
            UserDefaults.standard.set(resendInterval, forKey: Self.resendKey)
            controller.config.resendInterval = resendInterval
        }
    }

    let log = HoldLog()

    private let pairing: PairingStore
    private let controller: HoldController
    private let locationKeeper = BackgroundKeepAlive()
    private let audioKeeper = SilentAudioKeepAlive()
    private let network = NetworkWatcher()
    private var ticker: Timer?
    private var tickRunning = false
    private var vpnObserver: NSObjectProtocol?
    private var inBackground = false

    private static let resendKey = "anchor.resendInterval"
    private let favoritesKey = "anchor.favorites"
    private let recentsKey = "anchor.recents"

    init(pairing: PairingStore) {
        self.pairing = pairing
        let stored = UserDefaults.standard.double(forKey: Self.resendKey)
        let interval = stored > 0 ? stored : 5
        resendInterval = interval
        var config = HoldConfig()
        config.resendInterval = interval
        controller = HoldController(
            engine: IdeviceLocationEngine(pairing: pairing),
            store: UserDefaultsHoldStore(),
            log: log,
            config: config
        )
        favorites = SavedPlace.load(key: favoritesKey)
        recents = SavedPlace.load(key: recentsKey)

        controller.onChange = { [weak self] state in
            self?.apply(state)
        }
        controller.onEvent = { event in
            HoldNotifier.post(event)
        }
        locationKeeper.onLocation = { [weak self] location in
            guard let self else { return }
            let simulated = location.sourceInformation?.isSimulatedBySoftware ?? false
            Task { await self.controller.observed(Coordinate(location.coordinate), isSimulated: simulated) }
        }
        network.onChange = { [weak self] cellularOnly in
            guard let self else { return }
            Task { await self.controller.networkChanged(isCellularOnly: cellularOnly) }
        }
        network.start()
        vpnObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            // LocalDevVPN reconnecting is a path change for the tunnel: retry now.
            Task { @MainActor in
                guard let self else { return }
                await self.controller.networkChanged(isCellularOnly: self.network.isCellularOnly)
            }
        }
        startTicker()
    }

    // MARK: Status

    var isHolding: Bool { state != .idle }

    /// Best-known real device coordinate (only meaningful when not holding).
    var realCoordinate: CLLocationCoordinate2D? {
        locationKeeper.lastKnownCoordinate
    }

    // MARK: Commands

    func hold(_ coordinate: CLLocationCoordinate2D, name: String? = nil) {
        guard pairing.hasPairingFile else {
            lastError = "Сначала сделай сопряжение: Настройки → Сопряжение на этом iPhone."
            return
        }
        HoldNotifier.requestPermission()
        pin = coordinate
        pushNamedRecent(name: name ?? Self.coordinateLabel(coordinate), coordinate: coordinate)
        Task { await controller.start(Coordinate(coordinate)) }
    }

    func release() {
        Task {
            await controller.stop()
            refreshReleasePending()
        }
    }

    /// Scene phase hooks: when nothing is held (or being cleared), stop
    /// background location so the app does not run — and drain — forever.
    func appMovedToBackground() {
        inBackground = true
        updateLocationKeeper()
    }

    func appBecameActive() {
        inBackground = false
        locationKeeper.start()
    }

    /// Resume a point that was being held when the app was last killed.
    func restoreIfNeeded() {
        guard pairing.hasPairingFile else { return }
        Task { await controller.restoreIfNeeded() }
    }

    func startLocationUpdates() {
        locationKeeper.start()
    }

    // MARK: Wiring

    private func apply(_ newState: HoldState) {
        state = newState
        heldPoint = controller.point?.clCoordinate
        if newState == .idle {
            audioKeeper.stop()
        } else {
            audioKeeper.start()
            locationKeeper.start()
        }
        updateLocationKeeper()
    }

    private func refreshReleasePending() {
        let pending = controller.isClearPending
        if releasePending != pending { releasePending = pending }
        updateLocationKeeper()
    }

    private func updateLocationKeeper() {
        // Keep running while holding or while a release is still being retried.
        if inBackground, state == .idle, !controller.isClearPending {
            locationKeeper.stop()
        }
    }

    private func startTicker() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func tick() async {
        guard !tickRunning else { return }
        tickRunning = true
        await controller.tick()
        tickRunning = false
        refreshReleasePending()
        // controller.point can change without a state change (same-state moves).
        let point = controller.point?.clCoordinate
        if heldPoint?.latitude != point?.latitude || heldPoint?.longitude != point?.longitude {
            heldPoint = point
        }
    }

    // MARK: Places

    func addFavorite(name: String, coordinate: CLLocationCoordinate2D) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let place = SavedPlace(
            name: trimmed.isEmpty ? Self.coordinateLabel(coordinate) : trimmed,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
        if let existing = favorites.first(where: { $0.id == place.id }),
           Self.isGenericName(place.name),
           !Self.isGenericName(existing.name) {
            return
        }
        favorites.removeAll { $0.id == place.id }
        favorites.insert(place, at: 0)
        SavedPlace.save(favorites, key: favoritesKey)
    }

    func renameFavorite(_ place: SavedPlace, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = favorites.firstIndex(where: { $0.id == place.id }) else { return }
        favorites[index].name = trimmed
        SavedPlace.save(favorites, key: favoritesKey)
    }

    func removeFavorite(_ place: SavedPlace) {
        favorites.removeAll { $0.id == place.id }
        SavedPlace.save(favorites, key: favoritesKey)
    }

    func removeRecent(_ place: SavedPlace) {
        recents.removeAll { $0.id == place.id }
        SavedPlace.save(recents, key: recentsKey)
    }

    func suggestedFavoriteName(for coordinate: CLLocationCoordinate2D, fallback: String? = nil) -> String {
        if let fallback, !fallback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let recent = recents.first(where: {
            abs($0.latitude - coordinate.latitude) < 0.00015 && abs($0.longitude - coordinate.longitude) < 0.00015
        }), !Self.isGenericName(recent.name) {
            return recent.name
        }
        return Self.coordinateLabel(coordinate)
    }

    func pushNamedRecent(name: String, coordinate: CLLocationCoordinate2D) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let place = SavedPlace(
            name: trimmed.isEmpty ? Self.coordinateLabel(coordinate) : trimmed,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
        recents.removeAll {
            abs($0.latitude - place.latitude) < 0.00015 && abs($0.longitude - place.longitude) < 0.00015
        }
        recents.insert(place, at: 0)
        if recents.count > 20 { recents = Array(recents.prefix(20)) }
        SavedPlace.save(recents, key: recentsKey)
    }

    static func coordinateLabel(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
    }

    private static func isGenericName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        let parts = trimmed.split(separator: ",")
        return parts.count == 2
            && Double(parts[0].trimmingCharacters(in: .whitespaces)) != nil
            && Double(parts[1].trimmingCharacters(in: .whitespaces)) != nil
    }
}
