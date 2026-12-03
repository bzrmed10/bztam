import UIKit

/// Asks iOS for a little time when Bztam leaves the screen, so iCloud sync and SwiftData can finish writing
/// to the database before the app is suspended. Without it, iOS kills the app (0xdead10cc) when it goes to
/// sleep while still holding a lock on the store in the shared App Group folder.
@MainActor
enum BackgroundTime {
    private static var task: UIBackgroundTaskIdentifier = .invalid
    private static var watcher: Task<Void, Never>?

    /// Most of the time a few seconds is plenty; never more than iOS allows.
    static let minimum: Duration = .seconds(3)
    static let maximum: Duration = .seconds(25)

    static func begin() {
        guard task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "Finish saving") {
            // iOS is about to suspend: give the time back right away.
            MainActor.assumeIsolated { end() }
        }
        guard task != .invalid else { return }
        watcher?.cancel()
        watcher = Task { @MainActor in
            let started = ContinuousClock.now
            try? await Task.sleep(for: minimum)
            // Wait while an iCloud sync event is still running, up to the maximum.
            while !Task.isCancelled, SyncMonitor.shared.inProgress, ContinuousClock.now - started < maximum {
                try? await Task.sleep(for: .milliseconds(500))
            }
            end()
        }
    }

    static func end() {
        watcher?.cancel()
        watcher = nil
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
