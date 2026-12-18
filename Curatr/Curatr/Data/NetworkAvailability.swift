import Foundation
import Network

/// Moments the device has a usable network path again, for work that waits on connectivity —
/// `VoiceEntryTranscriptOutbox`'s drain (#98). Verified by toggling the network in the Simulator or
/// on a device, never by unit test: it is `NWPathMonitor` and nothing else.
enum NetworkAvailability {
    /// Whether there's a usable path right now, for Siri to say so before asking anything (#234).
    static func isAvailable() async -> Bool {
        for await path in NWPathMonitor() { return path.status == .satisfied }
        return false
    }

    /// Yields once as soon as a path is available — including straight away, if one already is —
    /// and again each time one returns after being lost. Monitoring stops when the consuming task is
    /// cancelled.
    static func becameAvailable() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            // Only touched from `monitor`'s own serial queue.
            nonisolated(unsafe) var wasAvailable = false
            monitor.pathUpdateHandler = { path in
                let isAvailable = path.status == .satisfied
                if isAvailable && !wasAvailable {
                    continuation.yield()
                }
                wasAvailable = isAvailable
            }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "io.curatr.NetworkAvailability"))
        }
    }
}
