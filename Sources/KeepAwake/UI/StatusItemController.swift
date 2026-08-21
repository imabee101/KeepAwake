import AppKit

/// Owns the `NSStatusItem` and its menu. Purely a view onto `RuleEngine` state — it
/// never decides anything itself, only reflects `Conditions`/blocker state and forwards
/// user actions (checkbox clicks) back to the engine.
final class StatusItemController: NSObject {
    private let engine: RuleEngine
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    private let externalDisplayItem = NSMenuItem()
    private let clamshellItem = NSMenuItem()
    private let acPowerItem = NSMenuItem()
    private let autoRuleItem = NSMenuItem()
    private let manualItem = NSMenuItem(title: "Keep Awake Now", action: #selector(toggleManual), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    init(engine: RuleEngine) {
        self.engine = engine
        super.init()
        for item in [externalDisplayItem, clamshellItem, acPowerItem, autoRuleItem] {
            item.isEnabled = false
        }
        manualItem.target = self
        loginItem.target = self

        let menu = NSMenu()
        menu.addItem(externalDisplayItem)
        menu.addItem(clamshellItem)
        menu.addItem(acPowerItem)
        menu.addItem(autoRuleItem)
        menu.addItem(.separator())
        menu.addItem(manualItem)
        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit KeepAwake", action: #selector(quit), keyEquivalent: "q")
            .target = self
        statusItem.menu = menu

        render(conditions: engine.conditions)
    }

    func render(conditions: Conditions) {
        externalDisplayItem.title = "External display: \(conditions.externalDisplayConnected ? "Yes" : "No")"
        clamshellItem.title = "Clamshell: \(conditions.clamshellClosed ? "Closed" : "Open")"
        acPowerItem.title = "AC power: \(conditions.acPowerConnected ? "Yes" : "No")"
        autoRuleItem.title = "Automatic rule: \(engine.auto.isActive ? "Active" : "Inactive")"
        manualItem.state = engine.manual.isActive ? .on : .off
        loginItem.state = LoginItem.isLoaded ? .on : .off

        let symbolName: String
        if engine.manual.isActive {
            symbolName = "cup.and.saucer.fill"
        } else if engine.auto.isActive {
            symbolName = "bolt.fill"
        } else {
            symbolName = "moon.zzz"
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "KeepAwake")
        image?.isTemplate = true
        statusItem.button?.image = image
    }

    @objc private func toggleManual() {
        engine.setManual(!engine.manual.isActive)
        render(conditions: engine.conditions)
    }

    @objc private func toggleLaunchAtLogin() {
        LoginItem.setLoaded(!LoginItem.isLoaded)
        render(conditions: engine.conditions)
    }

    @objc private func quit() {
        engine.shutdown()
        NSApp.terminate(nil)
    }
}
