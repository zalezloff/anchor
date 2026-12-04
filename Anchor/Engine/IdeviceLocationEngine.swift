import AnchorCore
import Foundation
import idevice

enum IdeviceEngineError: LocalizedError {
    case noPairing

    var errorDescription: String? {
        "Нет файла сопряжения. Открой Настройки → Сопряжение."
    }
}

/// `LocationSimulating` on top of idevice's DVT location simulation.
/// The blocking FFI calls run off the main thread; `LocationEngine`
/// serializes them on its own queue.
@MainActor
final class IdeviceLocationEngine: LocationSimulating {
    private let pairing: PairingStore

    init(pairing: PairingStore) {
        self.pairing = pairing
        // Without a timeout a read on a dead tunnel can block for minutes,
        // freezing the hold (HoldController also flags calls stuck > 15 s).
        idevice_set_global_timeout(10)
    }

    func set(_ coordinate: Coordinate) async throws {
        guard pairing.hasPairingFile else { throw IdeviceEngineError.noPairing }
        let path = pairing.pairingPath
        let ip = TunnelConfig.targetIP
        try await Self.run {
            LocationEngine.set(latitude: coordinate.latitude, longitude: coordinate.longitude, pairingPath: path, deviceIP: ip)
        }
    }

    func clear() async throws {
        guard pairing.hasPairingFile else { return }
        let path = pairing.pairingPath
        let ip = TunnelConfig.targetIP
        try await Self.run {
            LocationEngine.clear(pairingPath: path, deviceIP: ip)
        }
    }

    private nonisolated static func run(
        _ work: @escaping @Sendable () -> Result<Void, LocationEngineError>
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: work().mapError { $0 as Error })
            }
        }
    }
}
