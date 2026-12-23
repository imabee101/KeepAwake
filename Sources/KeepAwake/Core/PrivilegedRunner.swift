import Foundation
import os.log

enum PrivilegedResult: Equatable {
    case success
    case failure(String)
}

/// Runs only the two `pmset` commands allowed by `/etc/sudoers.d/com.imabee.keepawake`:
///   /usr/bin/pmset -a disablesleep 1
///   /usr/bin/pmset -a disablesleep 0
/// Always uses a fixed argv array — never a shell string.
enum PrivilegedRunner {
    private static let log = OSLog(subsystem: "com.imabee.keepawake", category: "PrivilegedRunner")

    static func setDisableSleep(_ enabled: Bool) -> PrivilegedResult {
        let value = enabled ? "1" : "0"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n", "/usr/bin/pmset", "-a", "disablesleep", value]

        let errorPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errorPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            let msg = "Failed to run sudo pmset: \(error.localizedDescription)"
            os_log("%{public}@", log: log, type: .error, msg)
            return .failure(msg)
        }

        if process.terminationStatus != 0 {
            let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let stderr = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            let reason: String
            if stderr.localizedCaseInsensitiveContains("password is required") ||
               stderr.localizedCaseInsensitiveContains("a password") {
                reason = "sudoers rule missing or invalid — run scripts/install.sh"
            } else if !stderr.isEmpty {
                reason = stderr
            } else {
                reason = "sudo pmset exited \(process.terminationStatus)"
            }

            os_log("pmset -a disablesleep %{public}@ failed: %{public}@", log: log, type: .error, value, reason)
            return .failure(reason)
        }

        return .success
    }
}
