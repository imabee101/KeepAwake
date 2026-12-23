import Foundation
import IOKit
import IOKit.pwr_mgt
import os.log

/// Abstraction over macOS sleep controls so `AwakeManager` can be thoroughly unit tested.
protocol SleepControlling: AnyObject {
    /// Reads the live OS `SleepDisabled` flag (not an in-memory boolean).
    var isSystemSleepDisabled: Bool { get }

    /// Whether the process currently holds `PreventUserIdleSystemSleep`.
    var isSystemAssertionHeld: Bool { get }

    /// Calls `sudo -n /usr/bin/pmset -a disablesleep 1|0`.
    func setSystemSleepDisabled(_ disabled: Bool) -> PrivilegedResult

    /// Acquires or releases `kIOPMAssertionTypePreventUserIdleSystemSleep`.
    /// Never acquires any display-sleep assertion.
    @discardableResult
    func setSystemAssertionHeld(_ held: Bool) -> Bool

    /// Immediately puts displays to sleep without sleeping the system.
    func sleepDisplayNow()
}

final class MacOSSleepControl: SleepControlling {
    private static let log = OSLog(subsystem: "com.imabee.keepawake", category: "MacOSSleepControl")
    private let systemAssertion = SystemAssertion()

    var isSystemSleepDisabled: Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != IO_OBJECT_NULL else {
            return false
        }
        defer { IOObjectRelease(service) }

        guard let value = IORegistryEntryCreateCFProperty(
            service,
            "SleepDisabled" as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() else {
            return false
        }

        if let boolValue = value as? Bool {
            return boolValue
        }
        if let numberValue = value as? NSNumber {
            return numberValue.boolValue
        }
        return false
    }

    var isSystemAssertionHeld: Bool {
        systemAssertion.isHeld
    }

    func setSystemSleepDisabled(_ disabled: Bool) -> PrivilegedResult {
        PrivilegedRunner.setDisableSleep(disabled)
    }

    @discardableResult
    func setSystemAssertionHeld(_ held: Bool) -> Bool {
        if held {
            return systemAssertion.acquire(
                type: kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                name: "KeepAwake: Keep Mac Awake (display allowed to sleep)"
            )
        } else {
            systemAssertion.release()
            return true
        }
    }

    func sleepDisplayNow() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            os_log("pmset displaysleepnow failed: %{public}@", log: Self.log, type: .error, error.localizedDescription)
        }
    }
}
