import Foundation

/// Two durable markers, surviving a crash of this app, that a fresh launch reads to tell
/// "what did the last process leave behind" apart from "this was never touched" — so
/// `RuleEngine.reconcileOnLaunch()` can reconcile instead of trusting in-memory state that
/// a crash just discarded.
///
/// - `disablesleep.applied`: whether *we* currently have `disablesleep` set to 1. Written
///   only by `DisableSleep`'s edges — `disablesleep` itself is a global,
///   process-lifetime-independent system flag, so this marker is the only way to detect a
///   flag stranded by a crash.
/// - `manual.enabled`: whether the user turned "Keep Awake Now" on. Written only by
///   `RuleEngine.setManual(_:)` on explicit user action — never by `revert()` or
///   `shutdown()`, so a clean quit or reboot doesn't forget a toggle the user asked to
///   persist. Read at launch to auto-restore manual across a crash/relaunch/reboot.
enum StateStore {
    private static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("KeepAwake", isDirectory: true)
    }()

    private static let markerFile = directory.appendingPathComponent("disablesleep.applied")
    private static let manualMarkerFile = directory.appendingPathComponent("manual.enabled")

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

    static func markManualEnabled(_ enabled: Bool) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if enabled {
            try? "1".write(to: manualMarkerFile, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: manualMarkerFile)
        }
    }

    static var wasManualEnabled: Bool {
        FileManager.default.fileExists(atPath: manualMarkerFile.path)
    }
}
