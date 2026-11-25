import os

/// Loggers for the app (design entry #70). Coach text and weights are never
/// logged above the debug level.
nonisolated enum Log {
    private static let subsystem = "io.github.jessn-dev.WorkoutApp"
    static let ffi = Logger(subsystem: subsystem, category: "ffi")
    static let db = Logger(subsystem: subsystem, category: "db")
    static let importing = Logger(subsystem: subsystem, category: "import")
    static let review = Logger(subsystem: subsystem, category: "review")
    /// Set saves, voids, failed saves and guard rejections (glance pass §8).
    /// Ids, positions, counts and error codes only: never weights, reps or
    /// exercise names.
    static let session = Logger(subsystem: subsystem, category: "session")
    /// Epic 1b backup: sync outcomes, marks, counts and error codes. Never
    /// payloads, credentials or identities.
    static let backup = Logger(subsystem: subsystem, category: "backup")
    /// Times a Log set tap until Last logged shows the new record.
    static let signposter = OSSignposter(subsystem: subsystem, category: "session")
}
