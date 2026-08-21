import AppKit
import CoreGraphics
import IOKit
import IOKit.pwr_mgt
import IOKit.ps
import os.log

/// Owns every OS-level "something changed" signal that should trigger a re-evaluation,
/// plus a 60s backstop timer as a correctness safety net (not a performance mechanism —
/// protects against the documented-possible case of a dropped IOKit notification around
/// sleep/wake). Fires `onSignal` on any of: AC power source change, clamshell state
/// change, display reconfiguration, wake from sleep, or the backstop tick. Callers decide
/// what to do with the signal — this type only detects "something might have changed."
///
/// Not designed for reuse: `start()` must be called exactly once, and `stop()` before
/// deinit — both C callbacks below hold an unretained pointer to `self`.
final class ConditionWatcher {
    var onSignal: (() -> Void)?

    private static let log = OSLog(subsystem: "com.imabee.keepawake", category: "ConditionWatcher")

    private var powerSourceRunLoopSource: CFRunLoopSource?
    private var clamshellNotificationPort: IONotificationPortRef?
    private var clamshellRunLoopSource: CFRunLoopSource?
    private var clamshellNotification: io_object_t = IO_OBJECT_NULL
    private var displayReconfigurationRegistered = false
    private var backstopTimer: Timer?

    func start() {
        startPowerSourceNotification()
        startClamshellNotification()
        startDisplayChangeObserver()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(handleSignal),
            name: NSWorkspace.didWakeNotification, object: nil
        )
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            self?.onSignal?()
        }
        timer.tolerance = 6
        RunLoop.main.add(timer, forMode: .common)
        backstopTimer = timer
    }

    func stop() {
        removeRunLoopSource(&powerSourceRunLoopSource)
        removeRunLoopSource(&clamshellRunLoopSource)
        if clamshellNotification != IO_OBJECT_NULL {
            IOObjectRelease(clamshellNotification)
            clamshellNotification = IO_OBJECT_NULL
        }
        if let port = clamshellNotificationPort {
            IONotificationPortDestroy(port)
            clamshellNotificationPort = nil
        }
        if displayReconfigurationRegistered {
            CGDisplayRemoveReconfigurationCallback(Self.displayReconfigurationCallback, Unmanaged.passUnretained(self).toOpaque())
            displayReconfigurationRegistered = false
        }
        NSWorkspace.shared.notificationCenter.removeObserver(
            self, name: NSWorkspace.didWakeNotification, object: nil
        )
        backstopTimer?.invalidate()
        backstopTimer = nil
    }

    private func removeRunLoopSource(_ source: inout CFRunLoopSource?) {
        guard let source else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
    }

    private func startPowerSourceNotification() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let watcher = Unmanaged<ConditionWatcher>.fromOpaque(context).takeUnretainedValue()
            watcher.onSignal?()
        }, context)?.takeRetainedValue() else {
            os_log("IOPSNotificationCreateRunLoopSource failed — AC power changes fall back to the 60s backstop", log: Self.log, type: .error)
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        powerSourceRunLoopSource = source
    }

    private func startClamshellNotification() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
            os_log("IONotificationPortCreate failed — clamshell changes fall back to the 60s backstop", log: Self.log, type: .error)
            return
        }
        guard let runLoopSourceUnmanaged = IONotificationPortGetRunLoopSource(port) else {
            os_log("IONotificationPortGetRunLoopSource returned nil — clamshell changes fall back to the 60s backstop", log: Self.log, type: .error)
            IONotificationPortDestroy(port)
            return
        }
        let runLoopSource = runLoopSourceUnmanaged.takeUnretainedValue()

        guard let service = SystemState.ioPMRootDomainService() else {
            os_log("IOPMrootDomain lookup failed — clamshell changes fall back to the 60s backstop", log: Self.log, type: .error)
            IONotificationPortDestroy(port)
            return
        }
        defer { IOObjectRelease(service) }

        let context = Unmanaged.passUnretained(self).toOpaque()
        var notification: io_object_t = IO_OBJECT_NULL
        let result = IOServiceAddInterestNotification(
            port, service, kIOGeneralInterest,
            { context, _, _, _ in
                guard let context else { return }
                let watcher = Unmanaged<ConditionWatcher>.fromOpaque(context).takeUnretainedValue()
                watcher.onSignal?()
            },
            context, &notification
        )
        guard result == KERN_SUCCESS else {
            os_log("IOServiceAddInterestNotification failed (%{public}d) — clamshell changes fall back to the 60s backstop", log: Self.log, type: .error, result)
            IONotificationPortDestroy(port)
            return
        }
        // Only added to the run loop once registration has fully succeeded, so a
        // failure path above never leaves a dangling source installed.
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        clamshellRunLoopSource = runLoopSource
        clamshellNotificationPort = port
        clamshellNotification = notification
    }

    // A stored, non-capturing callback so add/remove pass the identical C function
    // pointer — CGDisplayRemoveReconfigurationCallback requires that to unregister.
    // Tied to CGDisplayRegisterReconfigurationCallback (not
    // NSApplication.didChangeScreenParametersNotification) because it reflects the same
    // "online display" list `Conditions.swift`'s `externalDisplayConnected()` reads via
    // `CGGetOnlineDisplayList`, which can include a display that isn't in AppKit's
    // active-screen list (e.g. while the internal panel is asleep from lid-close).
    private static let displayReconfigurationCallback: CGDisplayReconfigurationCallBack = { _, _, userInfo in
        guard let userInfo else { return }
        Unmanaged<ConditionWatcher>.fromOpaque(userInfo).takeUnretainedValue().onSignal?()
    }

    private func startDisplayChangeObserver() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        let result = CGDisplayRegisterReconfigurationCallback(Self.displayReconfigurationCallback, context)
        guard result == .success else {
            os_log("CGDisplayRegisterReconfigurationCallback failed (%{public}d) — display changes fall back to the 60s backstop", log: Self.log, type: .error, result.rawValue)
            return
        }
        displayReconfigurationRegistered = true
    }

    @objc private func handleSignal() {
        onSignal?()
    }
}
