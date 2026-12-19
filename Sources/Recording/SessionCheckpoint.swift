import Foundation

/// Everything needed to finish a session after the app was closed or crashed.
nonisolated struct SessionCheckpoint: Codable, Equatable, Sendable {
    var startDate: Date
    var savedAt: Date
    var points: [TrackPoint]
    /// Total time spent paused, in seconds, up to `savedAt` or to `pausedSince`.
    var pausedDuration: TimeInterval
    /// Set while paused.
    var pausedSince: Date?
    var steps: Int
    var elevation: ElevationTracker
    var usesBarometer: Bool

    /// Recording time, without pauses, up to the moment the checkpoint was saved.
    var activeDuration: TimeInterval {
        let end = pausedSince ?? savedAt
        return max(0, end.timeIntervalSince(startDate) - pausedDuration)
    }
}

/// Stores the session in progress in one file on this iPhone. Nothing is synced or uploaded.
nonisolated enum SessionCheckpointStore {
    static var defaultURL: URL {
        URL.applicationSupportDirectory.appendingPathComponent("ActiveSession.json")
    }

    static func save(_ checkpoint: SessionCheckpoint, to url: URL = defaultURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(checkpoint)
        // Must stay writable while the phone is locked, because recording continues in the pocket.
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func load(from url: URL = defaultURL) -> SessionCheckpoint? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SessionCheckpoint.self, from: data)
    }

    static func delete(at url: URL = defaultURL) {
        try? FileManager.default.removeItem(at: url)
    }
}
