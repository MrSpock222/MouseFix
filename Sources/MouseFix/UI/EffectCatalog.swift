import Foundation
import SwiftUI

// MARK: - Names & hints for effects

extension Effect {
    var title: String {
        switch self {
        case .symbolicHotKey(let shk):
            switch shk {
            case SymbolicHotKey.missionControl: return L("Mission Control")
            case SymbolicHotKey.appExpose: return L("Application Windows")
            case SymbolicHotKey.showDesktop: return L("Show Desktop")
            case SymbolicHotKey.launchpad: return L("Launchpad")
            case SymbolicHotKey.lookUp: return L("Look Up & Quick Look")
            case SymbolicHotKey.moveLeftASpace: return L("Move Left a Space")
            case SymbolicHotKey.moveRightASpace: return L("Move Right a Space")
            case SymbolicHotKey.spotlight: return L("Spotlight")
            case SymbolicHotKey.siri: return L("Siri")
            case SymbolicHotKey.notificationCenter: return L("Notification Center")
            case SymbolicHotKey.doNotDisturb: return L("Do Not Disturb")
            default: return LF("System Shortcut %d", Int(shk))
            }
        case .smartZoom: return L("Smart Zoom")
        case .navigateBack: return L("Back")
        case .navigateForward: return L("Forward")
        case .mouseClick(let button):
            switch button {
            case 1: return L("Primary Click")
            case 2: return L("Secondary Click")
            case 3: return L("Middle Click")
            default: return LF("Click Button %d", button)
            }
        case .keyboardShortcut(let keyCode, let modifiers):
            return KeyboardLayout.shortcutString(keyCode: keyCode, modifiers: KeyboardModifiers(rawValue: modifiers))
        case .systemKey(let type):
            switch type {
            case SystemKey.brightnessDown: return L("Brightness Down")
            case SystemKey.brightnessUp: return L("Brightness Up")
            case SystemKey.rewind, SystemKey.previous: return L("Previous Track")
            case SystemKey.play: return L("Play / Pause")
            case SystemKey.fast, SystemKey.next: return L("Next Track")
            case SystemKey.mute: return L("Mute")
            case SystemKey.soundDown: return L("Volume Down")
            case SystemKey.soundUp: return L("Volume Up")
            case SystemKey.illuminationDown: return L("Keyboard Brightness Down")
            case SystemKey.illuminationUp: return L("Keyboard Brightness Up")
            default: return LF("System Key %d", Int(type))
            }
        case .dockSwipe: return L("Spaces & Mission Control")
        case .scrollSwipe: return L("Scroll & Navigate")
        case .fourFingerPinch: return L("Desktop & Launchpad")
        case .spaces: return L("Move Between Spaces")
        case .zoom: return L("Zoom In or Out")
        case .horizontal: return L("Horizontal Scroll")
        case .rotate: return L("Rotate")
        case .swift: return L("Swift Scroll")
        case .precise: return L("Precise Scroll")
        }
    }

    var hint: String? {
        switch self {
        case .symbolicHotKey(let shk):
            switch shk {
            case SymbolicHotKey.missionControl: return L("Show Mission Control")
            case SymbolicHotKey.appExpose: return L("Show all windows of the active app")
            case SymbolicHotKey.showDesktop: return L("Show the desktop")
            case SymbolicHotKey.launchpad: return L("Open Launchpad")
            case SymbolicHotKey.lookUp: return L("Look up words in the Dictionary, Quick Look files in Finder, and more.\n\nWorks like a Force click on an Apple Trackpad.")
            case SymbolicHotKey.moveLeftASpace: return L("Move one Space to the left")
            case SymbolicHotKey.moveRightASpace: return L("Move one Space to the right")
            default: return nil
            }
        case .smartZoom: return L("Zoom in or out in Safari and other apps.\n\nWorks like a two-finger double tap on an Apple Trackpad.")
        case .navigateBack: return L("Go back one page in Safari and other apps")
        case .navigateForward: return L("Go forward one page in Safari and other apps")
        case .mouseClick(let b) where b == 3:
            return L("Open links in a new tab, paste text in the Terminal, and more.\n\nWorks like clicking the middle mouse button (also called scroll wheel button or mouse button 3) on a standard mouse.")
        case .mouseClick(let b) where b == 1:
            return L("Works like clicking the primary mouse button (also called left button or mouse button 1) on a standard mouse.")
        case .mouseClick(let b) where b == 2:
            return L("Works like clicking the secondary mouse button (also called right mouse button or mouse button 2) on a standard mouse.")
        case .keyboardShortcut:
            return LF("Works like pressing '%@' on your keyboard", title)
        case .dockSwipe:
            return L("Move your mouse:\n - Up to show Mission Control\n - Down to show Application Windows\n - Left or Right to move between Spaces\n\nWorks like swiping with 3 fingers on an Apple Trackpad")
        case .scrollSwipe:
            return L("Scroll freely by moving your mouse in any direction\n\nAlso Navigate between pages in Safari, delete messages in Mail and more by moving your mouse left and right\n\nWorks like swiping with 2 fingers on an Apple Trackpad")
        case .fourFingerPinch:
            return L("Scroll up for Launchpad and down to show the Desktop\n\nWorks like Pinching with 4 fingers on an Apple Trackpad")
        case .spaces:
            return L("Scroll up to move left a Space and down to move right a Space\n\nWorks like swiping horizontally with 3 fingers on an Apple Trackpad")
        case .zoom:
            return L("Zoom in or out in Safari, Maps and other apps\n\nWorks like pinching to zoom on an Apple trackpad")
        case .horizontal:
            return L("Scroll left and right, navigate between pages in Safari, delete messages in Mail and more\n\nWorks like swiping horizontally with 2 fingers on an Apple Trackpad")
        case .rotate:
            return L("Rotate content in Apple Maps and other apps\n\nWorks like twisting with 2 fingers on an Apple Trackpad")
        case .swift:
            return L("Scroll long distances with minimal effort")
        case .precise:
            return L("Scroll small distances and use sensitive UI elements with precision")
        default:
            return nil
        }
    }
}

// MARK: - Menus

enum EffectMenuEntry {
    case effect(Effect)
    case separator
    case recordShortcut
    case submenu(title: String, hint: String?, entries: [EffectMenuEntry])
}

enum EffectCatalog {
    static func entries(for kind: TriggerKind, current: Effect?) -> [EffectMenuEntry] {
        switch kind {
        case .click, .hold:
            var list: [EffectMenuEntry] = [
                .effect(.symbolicHotKey(SymbolicHotKey.lookUp)),
                .effect(.smartZoom),
                .effect(.mouseClick(button: 3)),
                .separator,
                .effect(.navigateBack),
                .effect(.navigateForward),
                .separator,
                .effect(.symbolicHotKey(SymbolicHotKey.missionControl)),
                .effect(.symbolicHotKey(SymbolicHotKey.appExpose)),
                .effect(.symbolicHotKey(SymbolicHotKey.showDesktop)),
                .separator,
                .effect(.symbolicHotKey(SymbolicHotKey.launchpad)),
                .separator,
                .effect(.symbolicHotKey(SymbolicHotKey.moveLeftASpace)),
                .effect(.symbolicHotKey(SymbolicHotKey.moveRightASpace)),
                .separator,
                .recordShortcut,
            ]
            if case .keyboardShortcut = current, let current {
                list.append(.effect(current))
            }
            list.append(.separator)
            list.append(.submenu(title: L("Other Clicks"), hint: nil, entries: [
                .effect(.mouseClick(button: 1)),
                .effect(.mouseClick(button: 2)),
                .effect(.mouseClick(button: 4)),
                .effect(.mouseClick(button: 5)),
            ]))
            list.append(.submenu(title: L("\u{F8FF} Exclusive Keys"),
                                 hint: L("Choose keys that are only available on Apple keyboards"),
                                 entries: [
                .effect(.symbolicHotKey(SymbolicHotKey.spotlight)),
                .effect(.symbolicHotKey(SymbolicHotKey.siri)),
                .effect(.symbolicHotKey(SymbolicHotKey.notificationCenter)),
                .effect(.symbolicHotKey(SymbolicHotKey.doNotDisturb)),
                .separator,
                .effect(.systemKey(SystemKey.brightnessDown)),
                .effect(.systemKey(SystemKey.brightnessUp)),
                .separator,
                .effect(.systemKey(SystemKey.rewind)),
                .effect(.systemKey(SystemKey.play)),
                .effect(.systemKey(SystemKey.fast)),
                .separator,
                .effect(.systemKey(SystemKey.mute)),
                .effect(.systemKey(SystemKey.soundDown)),
                .effect(.systemKey(SystemKey.soundUp)),
            ]))
            return list
        case .drag:
            return [
                .effect(.dockSwipe),
                .effect(.scrollSwipe),
            ]
        case .scroll:
            return [
                .effect(.fourFingerPinch),
                .effect(.spaces),
                .separator,
                .effect(.zoom),
                .effect(.horizontal),
                .effect(.rotate),
                .separator,
                .effect(.swift),
                .effect(.precise),
            ]
        }
    }
}

// MARK: - Trigger descriptions

enum TriggerText {
    static func buttonName(_ button: Int) -> String {
        switch button {
        case 1: return L("Primary Button")
        case 2: return L("Secondary Button")
        case 3: return L("Middle Button")
        default: return LF("Button %d", button)
        }
    }

    /// Plain format with *emphasis* markers, e.g. "Click and *Drag* Button 4".
    /// With `includeButtonName == false` the button name is left out (used inside a button's group in the table),
    /// which gives e.g. "Click and *Drag*" – like in Mac Mouse Fix.
    static func rawText(for trigger: Trigger, modifiers: KeyboardModifiers, includeButtonName: Bool = true) -> String {
        let name = includeButtonName ? buttonName(trigger.button) : ""
        let level = min(max(trigger.level, 1), 3)
        let format: String
        switch (trigger.kind, level) {
        case (.click, 1): format = L("Click %@")
        case (.click, 2): format = L("Double Click %@")
        case (.click, _): format = L("Triple Click %@")
        case (.hold, 1): format = L("Hold %@")
        case (.hold, 2): format = L("Double Click and Hold %@")
        case (.hold, _): format = L("Triple Click and Hold %@")
        case (.drag, 1): format = L("Click and *Drag* %@")
        case (.drag, 2): format = L("Double Click and *Drag* %@")
        case (.drag, _): format = L("Triple Click and *Drag* %@")
        case (.scroll, 1): format = L("Click and *Scroll* %@")
        case (.scroll, 2): format = L("Double Click and *Scroll* %@")
        case (.scroll, _): format = L("Triple Click and *Scroll* %@")
        }
        var text = String(format: format, name)
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespaces)
        if !includeButtonName, let first = text.first {
            text = first.uppercased() + text.dropFirst()
        }
        return modifiers.isEmpty ? text : "\(modifiers.symbols) \(text)"
    }

    /// Converts *emphasis* markers into bold text (Mac Mouse Fix renders them bold).
    static func attributed(_ raw: String) -> AttributedString {
        var result = AttributedString()
        for (i, part) in raw.components(separatedBy: "*").enumerated() where !part.isEmpty {
            var piece = AttributedString(part)
            if i % 2 == 1 { piece.inlinePresentationIntent = .stronglyEmphasized }
            result += piece
        }
        return result
    }

    static func attributed(for trigger: Trigger, modifiers: KeyboardModifiers, includeButtonName: Bool = true) -> AttributedString {
        attributed(rawText(for: trigger, modifiers: modifiers, includeButtonName: includeButtonName))
    }
}
