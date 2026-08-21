import Foundation
import os.log

/// Runs exactly the two `pmset` invocations the sudoers rule (installed by
/// scripts/install.sh) grants passwordless: `pmset -a disablesleep 1` and `... 0`.
/// Argv is always a fixed literal array — never a shell string, never built from
/// interpolated input — so there is nothing here that could ever run anything else.
enum PrivilegedRunner {
    private static let log = OSLog(subsystem: "com.imabee.keepawake", category: "PrivilegedRunner")

    @discardableResult
    static func setDisableSleep(_ enabled: Bool) -> Bool {
        let argv = ["-n", "/usr/bin/pmset", "-a", "disablesleep", enabled ? "1" : "0"]
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = argv

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            os_log("failed to launch sudo pmset: %{public}@", log: log, type: .error, error.localizedDescription)
            return false
        }

        if process.terminationStatus != 0 {
            os_log(
                "sudo pmset -a disablesleep %{public}@ exited %{public}d — is the sudoers rule installed?",
                log: log, type: .error, enabled ? "1" : "0", process.terminationStatus
            )
            return false
        }
        return true
    }
}
