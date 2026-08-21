import Foundation

/// Loads/unloads the LaunchAgent that `scripts/install.sh` wrote to
/// `~/Library/LaunchAgents`. Never writes or removes the plist itself — install/uninstall
/// own that; this only flips whether launchd currently has it bootstrapped.
enum LoginItem {
    static let label = "com.imabee.keepawake"

    private static var plistPath: String {
        NSHomeDirectory() + "/Library/LaunchAgents/\(label).plist"
    }

    static var isRegistered: Bool {
        FileManager.default.fileExists(atPath: plistPath)
    }

    static var isLoaded: Bool {
        let result = run(["print", "gui/\(getuid())/\(label)"])
        return result == 0
    }

    static func setLoaded(_ loaded: Bool) {
        guard isRegistered else { return }
        if loaded {
            run(["bootstrap", "gui/\(getuid())", plistPath])
        } else {
            run(["bootout", "gui/\(getuid())/\(label)"])
        }
    }

    @discardableResult
    private static func run(_ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        } catch {
            return -1
        }
    }
}
