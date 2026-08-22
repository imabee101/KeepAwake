import CoreGraphics
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

/// The three raw, independently-observable facts the automatic rule is built from.
/// Nothing else feeds the rule — no heuristics, no timers-since-last-event, no app state.
struct Conditions: Equatable {
    var clamshellClosed: Bool
    var externalDisplayConnected: Bool
    var acPowerConnected: Bool

    var autoRuleShouldBeActive: Bool {
        clamshellClosed && externalDisplayConnected && acPowerConnected
    }

    /// Something is worth keeping lit: the internal panel (lid open), or an attached
    /// external one. Closed lid with no external display has no display to keep awake.
    var manualDisplayShouldStayLit: Bool {
        !clamshellClosed || externalDisplayConnected
    }
}

enum SystemState {
    /// The IOKit service both `clamshellClosed()` and `ConditionWatcher`'s clamshell
    /// interest notification register against. Caller must `IOObjectRelease` the result.
    static func ioPMRootDomainService() -> io_service_t? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        return service != IO_OBJECT_NULL ? service : nil
    }

    /// Reads `AppleClamshellState` from IOPMrootDomain. `true` means the lid is closed.
    static func clamshellClosed() -> Bool {
        guard let service = ioPMRootDomainService() else { return false }
        defer { IOObjectRelease(service) }

        guard let value = IORegistryEntryCreateCFProperty(
            service, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? Bool else {
            return false
        }
        return value
    }

    /// True if at least one non-built-in display is online (reported even while the
    /// internal panel is asleep from lid-close, unlike the "active" display list).
    static func externalDisplayConnected() -> Bool {
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return false
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetOnlineDisplayList(displayCount, &displays, &displayCount) == .success else {
            return false
        }
        return displays.contains { CGDisplayIsBuiltin($0) == 0 }
    }

    /// Reads `SleepDisabled` from IOPMrootDomain — mirrors `clamshellClosed()` exactly
    /// (same service, same `as? Bool` unwrap, same release pattern). `true` means
    /// `disablesleep` is currently in effect (the `SleepDisabled` key `pmset -g` reports).
    /// Unprivileged: this only reads the flag, never writes it — see `DisableSleep`.
    static func sleepDisabledFlag() -> Bool {
        guard let service = ioPMRootDomainService() else { return false }
        defer { IOObjectRelease(service) }

        guard let value = IORegistryEntryCreateCFProperty(
            service, "SleepDisabled" as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? Bool else {
            return false
        }
        return value
    }

    /// True if the Mac is currently drawing from AC power (not battery).
    static func acPowerConnected() -> Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sourceType = IOPSGetProvidingPowerSourceType(blob)?.takeRetainedValue() as String? else {
            return false
        }
        return sourceType == kIOPMACPowerKey
    }

    static func readNow() -> Conditions {
        Conditions(
            clamshellClosed: clamshellClosed(),
            externalDisplayConnected: externalDisplayConnected(),
            acPowerConnected: acPowerConnected()
        )
    }
}
