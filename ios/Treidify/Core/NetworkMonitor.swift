import Foundation
import Network
import Observation

/// Reachability for the offline banner and automatic refresh when the connection comes back.
@MainActor @Observable
final class NetworkMonitor {
    private(set) var isOnline = true
    private(set) var isExpensive = false
    /// Bumped each time the connection comes back, so screens can reload.
    private(set) var reconnects = 0
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self else { return }
                let online = path.status == .satisfied
                if online && !self.isOnline { self.reconnects += 1 }
                self.isOnline = online
                self.isExpensive = path.isExpensive
            }
        }
        monitor.start(queue: DispatchQueue(label: "treidify.network"))
    }
}
