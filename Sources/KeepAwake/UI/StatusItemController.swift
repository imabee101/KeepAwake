import AppKit

/// Menu-bar view onto `AwakeManager`. Never caches policy or runs sleep logic itself.
final class StatusItemController: NSObject, NSMenuDelegate {
    private let manager: AwakeManager
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    private let statusLine = NSMenuItem()
    private let sleepFlagLine = NSMenuItem()
    private let timerLine = NSMenuItem()
    private let toggleItem = NSMenuItem(title: "Keep Mac Awake", action: #selector(toggleAwake), keyEquivalent: "")
    private let durationRootItem = NSMenuItem(title: "Keep Awake For", action: nil, keyEquivalent: "")
    private var durationItems: [(DurationOption, NSMenuItem)] = []
    private let sleepDisplayItem = NSMenuItem(title: "Sleep Display Now", action: #selector(sleepDisplay), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    init(manager: AwakeManager) {
        self.manager = manager
        super.init()

        for item in [statusLine, sleepFlagLine, timerLine] {
            item.isEnabled = false
        }

        toggleItem.target = self
        sleepDisplayItem.target = self
        loginItem.target = self

        let durationMenu = NSMenu()
        for option in DurationOption.allCases {
            let item = NSMenuItem(title: option.title, action: #selector(selectDuration(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = option
            durationMenu.addItem(item)
            durationItems.append((option, item))
        }
        durationRootItem.submenu = durationMenu

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(statusLine)
        menu.addItem(sleepFlagLine)
        menu.addItem(timerLine)
        menu.addItem(.separator())
        menu.addItem(toggleItem)
        menu.addItem(durationRootItem)
        menu.addItem(sleepDisplayItem)
        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit KeepAwake", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        render()
    }

    func menuWillOpen(_ menu: NSMenu) {
        manager.verify()
        render()
    }

    func render() {
        let sleepDisabled = manager.isSystemSleepDisabledNow

        switch manager.state {
        case .awake:
            statusLine.title = "Status: Awake (screen sleeps normally)"
        case .off:
            statusLine.title = "Status: Normal sleep"
        case .error(let message):
            statusLine.title = "Error: \(message)"
        }

        sleepFlagLine.title = "System sleep: \(sleepDisabled ? "Disabled" : "Enabled")"

        if let remaining = manager.remainingTimeText() {
            timerLine.title = "Auto-off: \(remaining)"
            timerLine.isHidden = false
        } else {
            timerLine.isHidden = true
        }

        toggleItem.state = manager.desiredAwake ? .on : .off
        loginItem.state = LoginItem.isLoaded ? .on : .off
        loginItem.isEnabled = LoginItem.isRegistered

        for (option, item) in durationItems {
            item.state = (option == manager.activeDuration) ? .on : .off
        }

        let symbolName: String
        switch manager.state {
        case .awake:
            symbolName = "bolt.fill"
        case .off:
            symbolName = "moon.zzz"
        case .error:
            symbolName = "exclamationmark.triangle.fill"
        }

        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "KeepAwake")
        image?.isTemplate = true
        statusItem.button?.image = image
    }

    @objc private func toggleAwake() {
        manager.toggle()
    }

    @objc private func selectDuration(_ sender: NSMenuItem) {
        guard let option = sender.representedObject as? DurationOption else { return }
        manager.enable(duration: option)
    }

    @objc private func sleepDisplay() {
        manager.sleepDisplayNow()
    }

    @objc private func toggleLaunchAtLogin() {
        LoginItem.setLoaded(!LoginItem.isLoaded)
        render()
    }

    @objc private func quit() {
        manager.shutdown()
        NSApp.terminate(nil)
    }
}
