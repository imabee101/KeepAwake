import Foundation

enum AwakeState: Equatable {
    case off
    case awake
    case error(String)
}

enum DurationOption: Equatable, CaseIterable {
    case indefinite
    case minutes30
    case hours1
    case hours2
    case hours4
    case hours8

    var title: String {
        switch self {
        case .indefinite: return "Indefinitely"
        case .minutes30: return "30 minutes"
        case .hours1: return "1 hour"
        case .hours2: return "2 hours"
        case .hours4: return "4 hours"
        case .hours8: return "8 hours"
        }
    }

    var interval: TimeInterval? {
        switch self {
        case .indefinite: return nil
        case .minutes30: return 30 * 60
        case .hours1: return 60 * 60
        case .hours2: return 2 * 60 * 60
        case .hours4: return 4 * 60 * 60
        case .hours8: return 8 * 60 * 60
        }
    }
}

/// Single source of truth for KeepAwake.
///
/// Design principles:
/// - No clamshell/lid logic, no external-display logic, no AC-power logic.
/// - Never keeps the display awake — only prevents system sleep (including lid close).
/// - Never lies about state: every enable/disable/verify checks the live OS `SleepDisabled`
///   flag via `SleepControlling`. If `pmset` fails or the OS doesn't reflect the change,
///   `state` becomes `.error(...)` instead of falsely showing Awake.
final class AwakeManager {
    private let control: SleepControlling
    private let marker: MarkerStoring
    private let clock: () -> Date

    private(set) var desiredAwake = false
    private(set) var state: AwakeState = .off
    private(set) var endDate: Date?
    private(set) var activeDuration: DurationOption = .indefinite

    var onChange: (() -> Void)?

    init(
        control: SleepControlling = MacOSSleepControl(),
        marker: MarkerStoring = StateStore.shared,
        clock: @escaping () -> Date = { Date() }
    ) {
        self.control = control
        self.marker = marker
        self.clock = clock
    }

    /// Reads the live OS flag directly.
    var isSystemSleepDisabledNow: Bool {
        control.isSystemSleepDisabled
    }

    /// Runs once on launch to recover from a previous crash that left `disablesleep=1`.
    func reconcileOnLaunch() {
        control.setSystemAssertionHeld(false)
        if marker.wasDisableSleepApplied {
            let result = control.setSystemSleepDisabled(false)
            if case .success = result, !control.isSystemSleepDisabled {
                marker.setDisableSleepApplied(false)
                state = .off
            } else if case .failure(let reason) = result {
                state = .error("Could not reset sleep flag on launch: \(reason)")
            } else if control.isSystemSleepDisabled {
                state = .error("SleepDisabled is still 1 after reset attempt")
            }
        } else {
            state = .off
        }
        desiredAwake = false
        endDate = nil
        onChange?()
    }

    func toggle() {
        if desiredAwake {
            disable()
        } else {
            enable(duration: activeDuration)
        }
    }

    func enable(duration: DurationOption = .indefinite) {
        activeDuration = duration
        desiredAwake = true
        endDate = duration.interval.map { clock().addingTimeInterval($0) }

        applyAndVerify()
        onChange?()
    }

    func disable() {
        desiredAwake = false
        endDate = nil
        control.setSystemAssertionHeld(false)

        if control.isSystemSleepDisabled || marker.wasDisableSleepApplied {
            let result = control.setSystemSleepDisabled(false)
            if case .failure(let reason) = result {
                state = .error("Failed to re-enable normal sleep: \(reason)")
                onChange?()
                return
            }
            if control.isSystemSleepDisabled {
                state = .error("macOS still reports SleepDisabled = 1")
                onChange?()
                return
            }
        }

        marker.setDisableSleepApplied(false)
        state = .off
        onChange?()
    }

    /// Called on wake-from-sleep and on a lightweight watchdog timer.
    /// Ensures the timer hasn't expired and macOS hasn't cleared `SleepDisabled` out from under us.
    func verify() {
        guard desiredAwake else { return }

        if let endDate, clock() >= endDate {
            disable()
            return
        }

        if !control.isSystemSleepDisabled || !control.isSystemAssertionHeld {
            applyAndVerify()
            onChange?()
        }
    }

    func sleepDisplayNow() {
        control.sleepDisplayNow()
    }

    /// Called on clean app quit. Always restores stock macOS sleep behavior.
    func shutdown() {
        control.setSystemAssertionHeld(false)
        if desiredAwake || control.isSystemSleepDisabled || marker.wasDisableSleepApplied {
            let result = control.setSystemSleepDisabled(false)
            if case .success = result, !control.isSystemSleepDisabled {
                marker.setDisableSleepApplied(false)
            }
        }
        desiredAwake = false
        endDate = nil
        state = .off
    }

    func remainingTimeText(now: Date? = nil) -> String? {
        guard desiredAwake, let endDate else { return nil }
        let remaining = max(0, Int(endDate.timeIntervalSince(now ?? clock()).rounded(.up)))
        let hours = remaining / 3600
        let minutes = (remaining % 3600) / 60
        let seconds = remaining % 60
        if hours > 0 {
            return String(format: "%dh %02dm left", hours, minutes)
        } else if minutes > 0 {
            return String(format: "%dm left", minutes)
        } else {
            return "\(seconds)s left"
        }
    }

    private func applyAndVerify() {
        // Record marker before calling privileged pmset so a crash can always be cleaned up.
        marker.setDisableSleepApplied(true)

        let result = control.setSystemSleepDisabled(true)
        guard case .success = result else {
            if case .failure(let reason) = result {
                state = .error(reason)
            }
            control.setSystemAssertionHeld(false)
            return
        }

        guard control.isSystemSleepDisabled else {
            state = .error("pmset succeeded, but macOS still reports SleepDisabled = 0")
            control.setSystemAssertionHeld(false)
            return
        }

        control.setSystemAssertionHeld(true)
        state = .awake
    }
}
