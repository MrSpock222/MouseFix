import AppKit
import SwiftUI

/// Preferences-style tab controller (toolbar icons at the top) that resizes the window to fit each tab.
final class PrefsTabViewController: NSTabViewController {

    override func viewDidLoad() {
        tabStyle = .toolbar
        transitionOptions = [.allowUserInteraction]
        canPropagateSelectedChildViewControllerTitle = false // the window is always titled with the app name
        super.viewDidLoad()
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        view.window?.title = AppInfo.name
        ToastController.shared.close(animated: false)
        resizeWindow(animated: view.window?.isVisible ?? false)
        if let id = tabViewItem?.identifier as? String {
            UserDefaults.standard.set(id, forKey: "selectedTab")
        }
    }

    override func preferredContentSizeDidChange(for viewController: NSViewController) {
        super.preferredContentSizeDidChange(for: viewController)
        if viewController == tabViewItems[safe: selectedTabViewItemIndex]?.viewController {
            resizeWindow(animated: true)
        }
    }

    func resizeWindow(animated: Bool) {
        guard let window = view.window,
              let vc = tabViewItems[safe: selectedTabViewItemIndex]?.viewController else { return }
        var size = vc.preferredContentSize
        if size.width < 1 || size.height < 1 { size = vc.view.fittingSize }
        guard size.width > 1, size.height > 1 else { return }

        let newFrameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: size)).size
        var frame = window.frame
        guard abs(frame.size.width - newFrameSize.width) > 0.5 || abs(frame.size.height - newFrameSize.height) > 0.5 else { return }
        frame.origin.y += frame.size.height - newFrameSize.height // keep the top edge in place
        frame.origin.x += (frame.size.width - newFrameSize.width) / 2
        frame.size = newFrameSize
        window.setFrame(frame, display: true, animate: animated)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

final class MainWindowController: NSWindowController, NSWindowDelegate {
    private let tabs = PrefsTabViewController()
    private var accessibilitySheet: NSWindow?

    /// Called when the user closes the window.
    var onClose: (() -> Void)?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
                              styleMask: [.titled, .closable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self

        // Read before adding tabs – adding the first tab selects it, which overwrites the saved value
        let savedTab = UserDefaults.standard.string(forKey: "selectedTab")
        addTab(id: "general", label: L("General"), symbol: "gearshape", view: GeneralTab())
        addTab(id: "buttons", label: L("Buttons"), symbol: "rectangle", view: ButtonsTab())
        addTab(id: "scrolling", label: L("Scrolling"), symbol: "arrow.up.and.down", view: ScrollingTab())
        addTab(id: "about", label: L("About"), symbol: "info.circle", view: AboutTab())

        window.contentViewController = tabs
        if let saved = savedTab,
           let index = tabs.tabViewItems.firstIndex(where: { ($0.identifier as? String) == saved }) {
            tabs.selectedTabViewItemIndex = index
        }
        window.title = AppInfo.name
        tabs.resizeWindow(animated: false)
        window.center()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func addTab<V: View>(id: String, label: String, symbol: String, view: V) {
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        hosting.title = label
        let item = NSTabViewItem(viewController: hosting)
        item.identifier = id
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        tabs.addTabViewItem(item)
    }

    func show() {
        tabs.resizeWindow(animated: false)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        updateAccessibilitySheet()
    }

    func selectTab(_ id: String) {
        if let index = tabs.tabViewItems.firstIndex(where: { ($0.identifier as? String) == id }) {
            tabs.selectedTabViewItemIndex = index
        }
    }

    /// Shows a sheet asking for Accessibility access until it's granted.
    func updateAccessibilitySheet() {
        guard let window else { return }
        // Developer switch to inspect the UI without granting access: MOUSEFIX_SKIP_AX_SHEET=1
        let skip = ProcessInfo.processInfo.environment["MOUSEFIX_SKIP_AX_SHEET"] == "1"
        let granted = AppState.shared.accessibilityGranted || skip
        if !granted && accessibilitySheet == nil && window.isVisible {
            let hosting = NSHostingController(rootView: AccessibilityView())
            let sheet = NSWindow(contentViewController: hosting)
            accessibilitySheet = sheet
            window.beginSheet(sheet)
        } else if granted, let sheet = accessibilitySheet {
            window.endSheet(sheet)
            accessibilitySheet = nil
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let sheet = accessibilitySheet {
            window?.endSheet(sheet)
            accessibilitySheet = nil
        }
        AddFieldModel.shared.setHovering(false)
        onClose?()
    }
}
