import AppKit

/// Optional menu bar item that lets the user quickly toggle features (like the Mac Mouse Fix menu bar item).
final class StatusItemController: NSObject {
    private var item: NSStatusItem?
    private var buttonsItem = NSMenuItem()
    private var scrollingItem = NSMenuItem()

    var onOpen: (() -> Void)?
    var onQuit: (() -> Void)?

    func update(_ config: Config) {
        let visible = config.general.showMenuBarItem
        if visible && item == nil { create() }
        if !visible, let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
        buttonsItem.state = config.general.buttonsEnabled ? .on : .off
        scrollingItem.state = config.general.scrollingEnabled ? .on : .off
        buttonsItem.isEnabled = config.general.enabled
        scrollingItem.isEnabled = config.general.enabled
        item?.button?.appearsDisabled = !config.general.enabled
    }

    private func create() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "computermouse.fill", accessibilityDescription: AppInfo.name)
        item.button?.image?.isTemplate = true

        let menu = NSMenu()
        menu.autoenablesItems = false

        // Fresh items every time – a menu item can only belong to one menu
        buttonsItem = NSMenuItem()
        scrollingItem = NSMenuItem()
        buttonsItem.title = L("Buttons")
        buttonsItem.target = self
        buttonsItem.action = #selector(toggleButtons)
        menu.addItem(buttonsItem)

        scrollingItem.title = L("Scrolling")
        scrollingItem.target = self
        scrollingItem.action = #selector(toggleScrolling)
        menu.addItem(scrollingItem)

        let hint = NSMenuItem()
        hint.attributedTitle = NSAttributedString(
            string: LA("Quickly disable {app} features so you can work\nwith apps that aren't compatible yet"),
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        hint.isEnabled = false
        menu.addItem(hint)

        menu.addItem(.separator())

        let open = NSMenuItem(title: LA("Open {app}..."), action: #selector(openApp), keyEquivalent: "")
        open.target = self
        menu.addItem(open)

        let quit = NSMenuItem(title: LA("Quit {app}"), action: #selector(quitApp), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        self.item = item
    }

    @objc private func toggleButtons() {
        ConfigStore.shared.config.general.buttonsEnabled.toggle()
    }

    @objc private func toggleScrolling() {
        ConfigStore.shared.config.general.scrollingEnabled.toggle()
    }

    @objc private func openApp() { onOpen?() }
    @objc private func quitApp() { onQuit?() }
}
