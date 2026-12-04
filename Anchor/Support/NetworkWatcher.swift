import Foundation
import Network

/// Reports every meaningful network change (reachability, Wi‑Fi, cellular),
/// together with whether the phone is on cellular only.
final class NetworkWatcher {
    var onChange: ((_ isCellularOnly: Bool) -> Void)?
    private(set) var isCellularOnly = false
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.anchorhold.anchor.network")
    private var lastSignature: String?

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            let wifi = path.usesInterfaceType(.wifi)
            let cellular = path.usesInterfaceType(.cellular)
            let wired = path.usesInterfaceType(.wiredEthernet)
            let satisfied = path.status == .satisfied
            let cellularOnly = satisfied && cellular && !wifi
            let signature = "\(satisfied)-\(wifi)-\(cellular)-\(wired)"
            DispatchQueue.main.async {
                guard let self, self.lastSignature != signature else { return }
                let first = self.lastSignature == nil
                self.lastSignature = signature
                self.isCellularOnly = cellularOnly
                // The first report is the starting state, not a change.
                if !first { self.onChange?(cellularOnly) }
            }
        }
        monitor.start(queue: queue)
    }
}
