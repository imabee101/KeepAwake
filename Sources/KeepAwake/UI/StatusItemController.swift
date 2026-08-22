import AppKit

/// Owns the `NSStatusItem` and its menu. Purely a view onto `RuleEngine` state — it
/// never decides anything itself, only reflects `Conditions`/blocker state and forwards
/// user actions (checkbox clicks) back to the engine.
final class StatusItemController: NSObject, NSMenuDelegate {
    private let engine: RuleEngine
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    private let externalDisplayItem = NSMenuItem()
    private let clamshellItem = NSMenuItem()
    private let acPowerItem = NSMenuItem()
    private let autoRuleItem = NSMenuItem()
    private let sleepDisabledItem = NSMenuItem()
    private let manualItem = NSMenuItem(title: "Keep Awake Now", action: #selector(toggleManual), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    init(engine: RuleEngine) {
        self.engine = engine
        super.init()
        for item in [externalDisplayItem, clamshellItem, acPowerItem, autoRuleItem, sleepDisabledItem] {
            item.isEnabled = false
        }
        manualItem.target = self
        loginItem.target = self

        let menu = NSMenu()
        menu.addItem(externalDisplayItem)
        menu.addItem(clamshellItem)
        menu.addItem(acPowerItem)
        menu.addItem(autoRuleItem)
        menu.addItem(sleepDisabledItem)
        menu.addItem(.separator())
        menu.addItem(manualItem)
        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit KeepAwake", action: #selector(quit), keyEquivalent: "q")
            .target = self
        menu.delegate = self
        statusItem.menu = menu

        render(conditions: engine.conditions)
    }

    /// Re-reads conditions and refreshes `LoginItem.isLoaded` right when the menu is
    /// actually opened — catches anything the event-driven watcher missed or hasn't
    /// caught up to yet (bounded by its 60s backstop), and `LoginItem.isLoaded` in
    /// particular, since the user can toggle "Launch at Login" from System Settings
    /// directly. No background poll needed to keep a hidden menu "live".
    func menuWillOpen(_ menu: NSMenu) {
        engine.reevaluate()
        render(conditions: engine.conditions)
    }

    func render(conditions: Conditions) {
        externalDisplayItem.title = "External display: \(conditions.externalDisplayConnected ? "Yes" : "No")"
        clamshellItem.title = "Clamshell: \(conditions.clamshellClosed ? "Closed" : "Open")"
        acPowerItem.title = "AC power: \(conditions.acPowerConnected ? "Yes" : "No")"
        autoRuleItem.title = "Automatic rule: \(engine.auto.isActive ? "Active" : "Inactive")"
        // Read fresh, not cached — DisableSleep.shared.isVerifiedActive is only a snapshot
        // from the last acquire/release edge, so on its own it can't catch the flag being
        // cleared later by an MDM profile or another tool. Both must agree.
        let flagCurrentlySet = SystemState.sleepDisabledFlag()
        sleepDisabledItem.title = "Sleep disabled (system): \(flagCurrentlySet ? "Yes" : "No")"
        loginItem.state = LoginItem.isLoaded ? .on : .off

        // A checkmark that isn't actually backed by the disablesleep flag is exactly what
        // let the Mac sleep with "Keep Awake Now" on — never show enforced state that
        // isn't real. The menu checkmark (`manualItem.state`) must agree with the title/icon
        // below, not just with `engine.manual.isActive`.
        let isEnforced = engine.manual.isActive && DisableSleep.shared.isVerifiedActive && flagCurrentlySet
        let symbolName: String
        if engine.manual.isActive {
            if isEnforced {
                manualItem.title = "Keep Awake Now"
                manualItem.state = .on
                symbolName = "cup.and.saucer.fill"
            } else {
                manualItem.title = "Keep Awake Now — NOT ENFORCED (run scripts/install.sh)"
                manualItem.state = .mixed
                symbolName = "exclamationmark.triangle.fill"
            }
        } else {
            manualItem.title = "Keep Awake Now"
            manualItem.state = .off
            symbolName = engine.auto.isActive ? "bolt.fill" : "moon.zzz"
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "KeepAwake")
        image?.isTemplate = true
        statusItem.button?.image = image
    }

    @objc private func toggleManual() {
        // setManual already fires engine.onChange -> render(), unconditionally — a
        // second direct call here would just render the same state twice.
        engine.setManual(!engine.manual.isActive)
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
