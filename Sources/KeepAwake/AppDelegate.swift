import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let manager = AwakeManager()
    private var statusItemController: StatusItemController?
    private var watchdogTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        manager.reconcileOnLaunch()

        let controller = StatusItemController(manager: manager)
        statusItemController = controller
        manager.onChange = { [weak controller] in
            controller?.render()
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        // Lightweight watchdog: only acts when Keep Mac Awake is turned on,
        // handling auto-off timers and re-applying if macOS clears SleepDisabled.
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            self?.manager.verify()
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        watchdogTimer = timer
    }

    @objc private func systemDidWake() {
        manager.verify()
    }

    func applicationWillTerminate(_ notification: Notification) {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        NSWorkspace.shared.notificationCenter.removeObserver(
            self,
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        manager.shutdown()
    }
}
