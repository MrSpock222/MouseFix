import Foundation
import AppKit
import Carbon
import CMouseFixPrivate

/// Posting of synthetic events.
enum EventOutput {
    /// Value stored in `eventSourceUserData` so we can recognise our own events.
    static let marker: Int64 = 0x4D6F_7573_6546_6978 // "MouseFix"

    /// Self-test hook: when set, events are handed to it instead of being posted.
    static var testSink: ((CGEvent) -> Void)?

    /// Events are posted at the session level, which is *after* our HID-level event tap – so they never loop back.
    static func post(_ event: CGEvent) {
        if let testSink { testSink(event); return }
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        event.post(tap: .cgSessionEventTap)
    }

    static func isOwnEvent(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == marker
    }

    static var currentLocation: CGPoint { CGEvent(source: nil)?.location ?? .zero }
    static var currentFlags: CGEventFlags { CGEventSource.flagsState(.combinedSessionState) }

    // MARK: Mouse buttons

    private static func types(for button: Int) -> (down: CGEventType, up: CGEventType, drag: CGEventType, cgButton: CGMouseButton) {
        switch button {
        case 1: return (.leftMouseDown, .leftMouseUp, .leftMouseDragged, .left)
        case 2: return (.rightMouseDown, .rightMouseUp, .rightMouseDragged, .right)
        default: return (.otherMouseDown, .otherMouseUp, .otherMouseDragged, CGMouseButton(rawValue: UInt32(button - 1)) ?? .center)
        }
    }

    static func postMouseButton(_ button: Int, down: Bool, clickState: Int64 = 1, at location: CGPoint? = nil) {
        let t = types(for: button)
        guard let e = CGEvent(mouseEventSource: nil, mouseType: down ? t.down : t.up,
                              mouseCursorPosition: location ?? currentLocation, mouseButton: t.cgButton) else { return }
        e.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button - 1))
        e.setIntegerValueField(.mouseEventClickState, value: clickState)
        e.flags = currentFlags
        post(e)
    }

    static func postClick(button: Int, clicks: Int = 1, at location: CGPoint? = nil) {
        for i in 1...max(1, clicks) {
            postMouseButton(button, down: true, clickState: Int64(i), at: location)
            postMouseButton(button, down: false, clickState: Int64(i), at: location)
        }
    }

    // MARK: Keyboard

    static func postKeyboardShortcut(keyCode: UInt16, flags: CGEventFlags) {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false) else { return }
        let kbType = Int64(LMGetKbdType())
        down.setIntegerValueField(.keyboardEventKeyboardType, value: kbType)
        up.setIntegerValueField(.keyboardEventKeyboardType, value: kbType)
        down.flags = flags
        up.flags = flags
        post(down)
        post(up)
        // Reset the modifier state seen by apps
        if let reset = CGEvent(source: nil) {
            reset.flags = currentFlags
            post(reset)
        }
    }

    /// Media / brightness keys ("NSSystemDefined" events with subtype 8).
    static func postSystemKey(_ keyType: Int32) {
        func make(down: Bool) -> CGEvent? {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
            let data1 = (Int(keyType) << 16) | ((down ? 0xA : 0xB) << 8)
            return NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags,
                                      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0,
                                      context: nil, subtype: 8, data1: data1, data2: -1)?.cgEvent
        }
        if let d = make(down: true) { post(d) }
        if let u = make(down: false) { post(u) }
    }

    // MARK: Symbolic hot keys

    /// Triggers a macOS feature (Mission Control, Spaces, Launchpad …) by simulating the keyboard shortcut that is bound to it.
    /// If there is no usable binding, a temporary, unreachable binding is installed first (same approach as Mac Mouse Fix).
    static func postSymbolicHotKey(_ shk: Int32) {
        var keyEquivalent: UInt16 = 0, vkc: UInt16 = 0, mods: UInt32 = 0
        let ok = MFSHKGetValue(shk, &keyEquivalent, &vkc, &mods)
        let enabled = MFSHKIsEnabled(shk)
        let nullKey: UInt16 = 65535

        var reachableKeyCode: UInt16? = nil
        if ok && enabled {
            if keyEquivalent == nullKey {
                if vkc != nullKey { reachableKeyCode = vkc }
            } else if let scalar = Unicode.Scalar(keyEquivalent) {
                reachableKeyCode = KeyboardLayout.keyCode(for: String(Character(scalar)))
            }
        }

        let keyCode: UInt16
        let flags: CGEventFlags
        if let reachableKeyCode {
            keyCode = reachableKeyCode
            flags = CGEventFlags(rawValue: UInt64(mods))
        } else {
            MFSHKSetEnabled(shk, true)
            keyCode = UInt16(clamping: Int(shk) + 400) // out of reach of any real keyboard
            let newMods: UInt32 = UInt32(CGEventFlags.maskNumericPad.rawValue | CGEventFlags.maskSecondaryFn.rawValue)
            _ = MFSHKSetValue(shk, nullKey, keyCode, newMods)
            flags = CGEventFlags(rawValue: UInt64(newMods))
        }

        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false) else { return }
        let original = currentFlags
        down.flags = flags
        up.flags = original
        post(down)
        post(up)
    }
}

/// Executes button effects (click / hold triggers).
enum Actions {

    /// Self-test hook: when set, effects are handed to it instead of being executed.
    static var testSink: ((Effect) -> Void)?

    /// Must be called on the engine thread. Work that needs the main thread is dispatched there.
    static func execute(_ effect: Effect) {
        if let testSink { testSink(effect); return }
        switch effect {
        case .symbolicHotKey(let shk):
            DispatchQueue.main.async { EventOutput.postSymbolicHotKey(shk) }
        case .smartZoom:
            TouchSimulator.postSmartZoom()
        case .navigateBack:
            DispatchQueue.main.async { navigate(back: true) }
        case .navigateForward:
            DispatchQueue.main.async { navigate(back: false) }
        case .mouseClick(let button):
            EventOutput.postClick(button: button)
        case .keyboardShortcut(let keyCode, let modifiers):
            DispatchQueue.main.async {
                EventOutput.postKeyboardShortcut(keyCode: keyCode, flags: CGEventFlags(rawValue: modifiers))
            }
        case .systemKey(let type):
            DispatchQueue.main.async { EventOutput.postSystemKey(type) }
        default:
            break // drag & scroll effects are handled by their own engines
        }
    }

    // MARK: Universal Back and Forward

    private enum BackForwardMethod {
        case mouseButton, navigationSwipe, commandBracket, commandArrow, optionCommandBracket
    }

    /// Different apps understand different back/forward inputs. This mapping follows Mac Mouse Fix.
    private static func method(for bundleID: String?) -> BackForwardMethod {
        guard let id = bundleID, !id.isEmpty else { return .mouseButton }
        let table: [(String, BackForwardMethod)] = [
            ("com.operasoftware.Opera", .navigationSwipe),
            ("com.binarynights.ForkLift", .navigationSwipe),
            ("org.zotero.zotero", .commandBracket),
            ("com.apple.systempreferences", .commandBracket),
            ("com.apple.AppStore", .commandBracket),
            ("com.adobe.Acrobat.Pro", .commandArrow),
            ("dev.warp.Warp", .commandBracket),
            ("com.apple.Music", .commandBracket),
            ("com.apple.iCal", .commandArrow),
            ("com.apple.AddressBook", .commandBracket),
            ("com.apple.Notes", .optionCommandBracket),
            ("com.apple.freeform", .optionCommandBracket),
            ("com.apple.TV", .commandBracket),
            ("com.apple.iBooksX", .commandBracket),
            ("com.apple.Preview", .commandBracket),
        ]
        for (prefix, m) in table where id.hasPrefix(prefix) { return m }
        if id.hasPrefix("com.apple.") { return .navigationSwipe }
        return .mouseButton
    }

    /// Main thread only (uses the keyboard layout APIs).
    static func navigate(back: Bool) {
        let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        switch method(for: bundleID) {
        case .mouseButton:
            EventOutput.postClick(button: back ? 4 : 5)
        case .navigationSwipe:
            Engine.shared.perform { TouchSimulator.postNavigationSwipe(left: back) }
        case .commandBracket:
            let key = KeyboardLayout.keyCode(for: back ? "[" : "]") ?? UInt16(back ? kVK_ANSI_LeftBracket : kVK_ANSI_RightBracket)
            EventOutput.postKeyboardShortcut(keyCode: key, flags: .maskCommand)
        case .commandArrow:
            EventOutput.postKeyboardShortcut(keyCode: UInt16(back ? kVK_LeftArrow : kVK_RightArrow),
                                             flags: [.maskCommand, .maskSecondaryFn, .maskNumericPad])
        case .optionCommandBracket:
            let key = KeyboardLayout.keyCode(for: back ? "[" : "]") ?? UInt16(back ? kVK_ANSI_LeftBracket : kVK_ANSI_RightBracket)
            EventOutput.postKeyboardShortcut(keyCode: key, flags: [.maskCommand, .maskAlternate])
        }
    }
}
