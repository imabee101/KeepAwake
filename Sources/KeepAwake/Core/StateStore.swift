import Foundation

/// Durable marker of whether *we* currently have `disablesleep` set to 1.
///
/// `disablesleep` is a global, process-lifetime-independent system flag — it survives
/// a crash of this app. The marker lets a fresh launch tell "I left this set and never
/// cleared it" apart from "this was never touched", so it can reconcile instead of
/// trusting in-memory state that a crash just discarded.
enum StateStore {
    private static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("KeepAwake", isDirectory: true)
    }()

    private static let markerFile = directory.appendingPathComponent("disablesleep.applied")

    static func markDisableSleepApplied(_ applied: Bool) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if applied {
            try? "1".write(to: markerFile, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: markerFile)
        }
    }

    static var wasDisableSleepApplied: Bool {
        FileManager.default.fileExists(atPath: markerFile.path)
    }
}
