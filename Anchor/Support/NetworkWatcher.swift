import Foundation
import Network

/// Reports whether the phone is on cellular only, and every change of that.
final class NetworkWatcher {
    var onChange: ((_ isCellularOnly: Bool) -> Void)?
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.anchorhold.anchor.network")
    private var last: Bool?

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            let cellularOnly = path.status == .satisfied
                && path.usesInterfaceType(.cellular)
                && !path.usesInterfaceType(.wifi)
            DispatchQueue.main.async {
                guard let self, self.last != cellularOnly else { return }
                self.last = cellularOnly
                self.onChange?(cellularOnly)
            }
        }
        monitor.start(queue: queue)
    }
}
