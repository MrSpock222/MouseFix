import AppKit
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: MainWindowController?
    private let statusItem = StatusItemController()
    private let store = ConfigStore.shared
    private let appState = AppState.shared
    private var reallyQuit = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMainMenu()

        // Engine
        Engine.shared.start()
        Engine.shared.apply(store.config)
        Engine.shared.setAccessibilityGranted(appState.accessibilityGranted)
        _ = AddFieldModel.shared // hooks up add-mode capture

        appState.onAccessibilityChange = { [weak self] granted in
            Engine.shared.setAccessibilityGranted(granted)
            self?.windowController?.updateAccessibilitySheet()
        }
        appState.startAccessibilityPolling()

        var lastConfig = store.config
        store.onChange = { [weak self] config in
            Engine.shared.apply(config)
            self?.statusItem.update(config)
            if config.general.enabled != lastConfig.general.enabled {
                self?.appState.syncLoginItem(enabled: config.general.enabled)
            }
            CaptureToasts.show(old: lastConfig, new: config, in: self?.windowController?.window)
            lastConfig = config
        }

        statusItem.onOpen = { [weak self] in self?.showMainWindow() }
        statusItem.onQuit = { [weak self] in self?.terminateCompletely() }
        statusItem.update(store.config)
        appState.syncLoginItem(enabled: store.config.general.enabled)

        let launchedInBackground = Self.launchedAsLoginItem() && store.config.general.enabled && appState.accessibilityGranted
        if launchedInBackground {
            NSApp.setActivationPolicy(.accessory)
        } else {
            showMainWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNow()
    }

    // MARK: Window

    func showMainWindow() {
        if windowController == nil {
            let wc = MainWindowController()
            wc.onClose = { [weak self] in self?.windowDidClose() }
            windowController = wc
        }
        NSApp.setActivationPolicy(.regular)
        windowController?.show()
        NSApp.activate(ignoringOtherApps: true)
        Updater.checkIfNeeded()
    }

    private func windowDidClose() {
        // Like Mac Mouse Fix: the mouse enhancements keep running in the background after the window is closed / the app is quit.
        if store.config.general.enabled && !reallyQuit {
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.terminate(nil)
        }
    }

    /// Cmd+Q in the app menu: closes the settings but keeps the enhancements running (if enabled).
    @objc func quitSettings(_ sender: Any?) {
        if store.config.general.enabled {
            windowController?.close()
            NSApp.setActivationPolicy(.accessory)
        } else {
            terminateCompletely()
        }
    }

    @objc func terminateCompletely() {
        reallyQuit = true
        NSApp.terminate(nil)
    }

    @objc private func showAbout(_ sender: Any?) {
        showMainWindow()
        windowController?.selectTab("about")
    }

    private static func launchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == AEEventID(kAEOpenApplication)
            && event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    // MARK: Main menu

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()
        let name = AppInfo.name

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: name)
        appMenu.addItem(withTitle: LA("About {app}"), action: #selector(showAbout(_:)), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: LA("Hide {app}"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: L("Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: L("Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: LA("Quit {app}"), action: #selector(quitSettings(_:)), keyEquivalent: "q").target = self
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: L("Edit"))
        editMenu.addItem(withTitle: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: L("Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: L("Window"))
        windowMenu.addItem(withTitle: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: L("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.windowsMenu = windowMenu

        let helpItem = NSMenuItem()
        let helpMenu = NSMenu(title: L("Help"))
        helpMenu.addItem(withTitle: L("Original Project on GitHub"), action: #selector(openOriginal), keyEquivalent: "").target = self
        helpItem.submenu = helpMenu
        main.addItem(helpItem)
        NSApp.helpMenu = helpMenu

        return main
    }

    @objc private func openOriginal() {
        NSWorkspace.shared.open(AppInfo.originalProjectURL)
    }
}
