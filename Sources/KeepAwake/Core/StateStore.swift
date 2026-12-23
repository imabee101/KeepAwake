import Foundation

protocol MarkerStoring: AnyObject {
    var wasDisableSleepApplied: Bool { get }
    func setDisableSleepApplied(_ applied: Bool)
}

/// Durable marker tracking whether KeepAwake set `disablesleep` to 1.
/// `disablesleep` is a global macOS flag that survives crashes, so on the next
/// launch we check this marker and force-clear `disablesleep` back to 0.
final class StateStore: MarkerStoring {
    static let shared = StateStore()

    private let directory: URL
    private let markerFile: URL

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KeepAwake", isDirectory: true)
        self.directory = base
        self.markerFile = base.appendingPathComponent("disablesleep.applied")
    }

    var wasDisableSleepApplied: Bool {
        FileManager.default.fileExists(atPath: markerFile.path)
    }

    func setDisableSleepApplied(_ applied: Bool) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if applied {
            try? "1".write(to: markerFile, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: markerFile)
        }
    }
}
