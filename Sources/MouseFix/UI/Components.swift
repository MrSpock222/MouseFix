import SwiftUI
import AppKit
import Carbon

/// `@State` is implemented as a compiler macro in the macOS 27 SDK, and the macro plugin only ships with Xcode.
/// This alias refers to the classic property wrapper so the project also builds with the Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>

// MARK: - Styling helpers

/// Small, secondary text shown below a setting – like the hints in Mac Mouse Fix.
struct HintText: View {
    let text: String
    var markdown = false
    /// Render single-asterisk *emphasis* as bold (Mac Mouse Fix style) instead of italic.
    var boldEmphasis = false

    init(_ text: String, markdown: Bool = false, boldEmphasis: Bool = false) {
        self.text = text
        self.markdown = markdown
        self.boldEmphasis = boldEmphasis
    }

    var body: some View {
        Group {
            if boldEmphasis {
                Text(TriggerText.attributed(text))
            } else if markdown, let attributed = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
                Text(attributed)
            } else {
                Text(text)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A checkbox with a hint below its title.
struct CheckboxWithHint: View {
    let title: String
    let hint: String?
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.checkbox)
            if let hint {
                HintText(hint)
                    .padding(.leading, 20)
            }
        }
    }
}

// MARK: - Effect pop up button

/// Native NSPopUpButton showing the effect menu for one remap (supports separators, submenus and tooltips).
struct EffectPopUpButton: NSViewRepresentable {
    let kind: TriggerKind
    let current: Effect?
    /// When true the menu opens by itself (used right after the user captured a new trigger).
    let autoOpen: Bool
    let onSelect: (Effect) -> Void
    let onRecordShortcut: () -> Void
    /// Called after an auto-opened menu closed. `selected` tells whether the user picked something.
    let onAutoOpenFinished: (_ selected: Bool) -> Void
    var tableStyle = false

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        if tableStyle {
            // Flat look like the pop up buttons in Mac Mouse Fix's remap table
            button.isBordered = false
        }
        button.target = context.coordinator
        button.action = #selector(Coordinator.picked(_:))
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.rebuild(button)

        if autoOpen && !coordinator.didAutoOpen {
            coordinator.didAutoOpen = true
            DispatchQueue.main.async {
                coordinator.didPickDuringAutoOpen = false
                button.performClick(nil) // blocks until the menu closes
                coordinator.parent?.onAutoOpenFinished(coordinator.didPickDuringAutoOpen)
            }
        } else if !autoOpen {
            coordinator.didAutoOpen = false
        }
    }

    final class Coordinator: NSObject, NSMenuDelegate {
        var parent: EffectPopUpButton?
        var isMenuOpen = false
        var didAutoOpen = false
        var didPickDuringAutoOpen = false
        private var effects: [Effect] = []
        private static let recordTag = -2
        private static let placeholderTag = -1

        func menuWillOpen(_ menu: NSMenu) { isMenuOpen = true }
        func menuDidClose(_ menu: NSMenu) { isMenuOpen = false }

        func rebuild(_ button: NSPopUpButton) {
            // Never swap the menu while the user is navigating it
            guard let parent, !isMenuOpen else { return }
            let menu = NSMenu()
            menu.delegate = self
            effects = []
            var selectedItem: NSMenuItem?

            if parent.current == nil {
                let placeholder = NSMenuItem(title: L("Choose an Effect…"), action: nil, keyEquivalent: "")
                placeholder.tag = Self.placeholderTag
                placeholder.isEnabled = false
                menu.addItem(placeholder)
                selectedItem = placeholder
            }

            func add(_ entries: [EffectMenuEntry], to menu: NSMenu) {
                for entry in entries {
                    switch entry {
                    case .separator:
                        menu.addItem(.separator())
                    case .effect(let effect):
                        let item = NSMenuItem(title: effect.title, action: #selector(picked(_:)), keyEquivalent: "")
                        item.target = self
                        item.tag = effects.count
                        item.toolTip = effect.hint
                        effects.append(effect)
                        menu.addItem(item)
                        if effect == parent.current { selectedItem = item }
                    case .recordShortcut:
                        let item = NSMenuItem(title: L("Keyboard Shortcut..."), action: #selector(picked(_:)), keyEquivalent: "")
                        item.target = self
                        item.tag = Self.recordTag
                        item.toolTip = L("Type a keyboard shortcut, then use it from your mouse")
                        menu.addItem(item)
                    case .submenu(let title, let hint, let children):
                        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                        item.toolTip = hint
                        let sub = NSMenu(title: title)
                        add(children, to: sub)
                        item.submenu = sub
                        menu.addItem(item)
                    }
                }
            }
            add(EffectCatalog.entries(for: parent.kind, current: parent.current), to: menu)

            // Effects that live in a submenu can't be "selected" in the pop up – show them as an extra top level item
            if let current = parent.current, selectedItem == nil {
                let item = NSMenuItem(title: current.title, action: #selector(picked(_:)), keyEquivalent: "")
                item.target = self
                item.tag = effects.count
                effects.append(current)
                menu.insertItem(.separator(), at: 0)
                menu.insertItem(item, at: 0)
                selectedItem = item
            }

            button.menu = menu
            if let selectedItem { button.select(selectedItem) }
        }

        @objc func picked(_ sender: Any?) {
            guard let parent else { return }
            let item: NSMenuItem?
            if let menuItem = sender as? NSMenuItem { item = menuItem }
            else { item = (sender as? NSPopUpButton)?.selectedItem }
            guard let item else { return }
            if item.tag == Self.recordTag {
                didPickDuringAutoOpen = true
                parent.onRecordShortcut()
            } else if item.tag >= 0 && item.tag < effects.count {
                didPickDuringAutoOpen = true
                parent.onSelect(effects[item.tag])
            }
        }
    }
}

// MARK: - Keyboard shortcut recorder

/// Captures the next key combination the user types (used for the "Keyboard Shortcut..." effect).
final class ShortcutRecorder: ObservableObject {
    @Published var liveModifiers: KeyboardModifiers = []
    private var monitor: Any?

    func start(onCapture: @escaping (UInt16, UInt64) -> Void, onCancel: @escaping () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged, .leftMouseDown]) { [weak self] event in
            guard let self else { return event }
            switch event.type {
            case .flagsChanged:
                self.liveModifiers = KeyboardModifiers(rawValue: UInt64(event.modifierFlags.rawValue))
                return nil
            case .keyDown:
                let mods = KeyboardModifiers(rawValue: UInt64(event.modifierFlags.rawValue))
                if event.keyCode == UInt16(kVK_Escape) && mods.isEmpty {
                    self.stop(); onCancel()
                    return nil
                }
                if KeyboardLayout.modifierKeyCodes.contains(event.keyCode) { return nil }
                // Keep fn / numpad bits – some keys (arrows, F-keys) need them to be posted correctly
                let keep = KeyboardModifiers.relevantMask | CGEventFlags.maskSecondaryFn.rawValue | CGEventFlags.maskNumericPad.rawValue
                let flags = UInt64(event.modifierFlags.rawValue) & keep
                self.stop()
                onCapture(event.keyCode, flags)
                return nil
            case .leftMouseDown:
                self.stop(); onCancel()
                return event
            default:
                return event
            }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        liveModifiers = []
    }

    deinit { stop() }
}

// MARK: - Modifier capture field

/// A small field that shows a keyboard modifier combination (e.g. "⌥") and lets the user record a new one.
struct ModifierCaptureField: View {
    @Binding var value: KeyboardModifiers
    @ViewState private var capturing = false
    @ViewState private var live: KeyboardModifiers = []
    @ViewState private var peak: KeyboardModifiers = []
    @ViewState private var monitor: Any?

    var body: some View {
        Button {
            capturing ? stopCapture(commit: false) : startCapture()
        } label: {
            Text(displayText)
                .font(.system(size: 12, weight: .medium))
                .frame(minWidth: 26)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(capturing ? .accentColor : nil)
        .help(capturing ? L("Press modifier keys, then release them. Press Delete to remove.") : L("Click to change"))
        .onDisappear { stopCapture(commit: false) }
    }

    private var displayText: String {
        if capturing { return live.isEmpty ? (peak.isEmpty ? "…" : peak.symbols) : live.symbols }
        return value.isEmpty ? "–" : value.symbols
    }

    private func startCapture() {
        capturing = true
        live = []
        peak = []
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .leftMouseDown]) { event in
            switch event.type {
            case .flagsChanged:
                let mods = KeyboardModifiers(rawValue: UInt64(event.modifierFlags.rawValue))
                live = mods
                if mods.rawValue.nonzeroBitCount >= peak.rawValue.nonzeroBitCount { peak = mods }
                if mods.isEmpty && !peak.isEmpty { stopCapture(commit: true) }
                return nil
            case .keyDown:
                if event.keyCode == UInt16(kVK_Delete) || event.keyCode == UInt16(kVK_ForwardDelete) {
                    peak = []
                    value = []
                    stopCapture(commit: false)
                } else if event.keyCode == UInt16(kVK_Escape) {
                    stopCapture(commit: false)
                }
                return nil
            default:
                stopCapture(commit: false)
                return event
            }
        }
    }

    private func stopCapture(commit: Bool) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if commit && !peak.isEmpty { value = peak }
        capturing = false
        live = []
    }
}

// MARK: - Misc

extension View {
    /// Standard width/padding for a settings tab.
    func tabContent(width: CGFloat, horizontalPadding: CGFloat = 30, top: CGFloat = 20, bottom: CGFloat = 20) -> some View {
        self
            .padding(.horizontal, horizontalPadding)
            .padding(.top, top)
            .padding(.bottom, bottom)
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
    }
}
