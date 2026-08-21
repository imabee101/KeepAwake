import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine = RuleEngine()
    private var statusItemController: StatusItemController?
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.reconcileOnLaunch()

        let controller = StatusItemController(engine: engine)
        statusItemController = controller
        engine.onChange = { [weak controller] conditions in
            controller?.render(conditions: conditions)
        }

        // Single 1s poll re-derives all three conditions fresh every tick — see
        // RuleEngine.reevaluate(). No separate notification wiring per signal.
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.engine.reevaluate()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        engine.shutdown()
    }
}
