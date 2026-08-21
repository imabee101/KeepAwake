import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine = RuleEngine()
    private var statusItemController: StatusItemController?
    private let watcher = ConditionWatcher()

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.reconcileOnLaunch()

        let controller = StatusItemController(engine: engine)
        statusItemController = controller
        engine.onChange = { [weak controller] conditions in
            controller?.render(conditions: conditions)
        }

        // Event-driven triggers (AC power, clamshell, display, wake) plus a 60s
        // backstop — see ConditionWatcher. Each signal re-derives all three
        // conditions fresh via RuleEngine.reevaluate(); no caching, no debouncing.
        watcher.onSignal = { [weak self] in
            self?.engine.reevaluate()
        }
        watcher.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        watcher.stop()
        engine.shutdown()
    }
}
