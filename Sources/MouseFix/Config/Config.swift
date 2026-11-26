import Foundation
import CoreGraphics

// MARK: - Keyboard modifiers

/// Subset of CGEventFlags we care about (⌃ ⌥ ⇧ ⌘), stored as a plain integer so it is Codable.
struct KeyboardModifiers: OptionSet, Codable, Hashable {
    let rawValue: UInt64

    static let shift    = KeyboardModifiers(rawValue: CGEventFlags.maskShift.rawValue)
    static let control  = KeyboardModifiers(rawValue: CGEventFlags.maskControl.rawValue)
    static let option   = KeyboardModifiers(rawValue: CGEventFlags.maskAlternate.rawValue)
    static let command  = KeyboardModifiers(rawValue: CGEventFlags.maskCommand.rawValue)

    /// Must not reference the static members above (they are created through `init(rawValue:)`, which reads this mask).
    static let relevantMask: UInt64 = CGEventFlags.maskShift.rawValue | CGEventFlags.maskControl.rawValue
        | CGEventFlags.maskAlternate.rawValue | CGEventFlags.maskCommand.rawValue

    init(rawValue: UInt64) { self.rawValue = rawValue & KeyboardModifiers.relevantMask }
    init(flags: CGEventFlags) { self.init(rawValue: flags.rawValue) }

    var cgFlags: CGEventFlags { CGEventFlags(rawValue: rawValue) }

    /// Human readable, in the canonical macOS order ⌃⌥⇧⌘
    var symbols: String {
        var s = ""
        if contains(.control) { s += "⌃" }
        if contains(.option)  { s += "⌥" }
        if contains(.shift)   { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }
}

// MARK: - Triggers

enum TriggerKind: String, Codable, CaseIterable {
    case click, hold, drag, scroll

    var sortOrder: Int {
        switch self { case .click: 0; case .hold: 1; case .drag: 2; case .scroll: 3 }
    }
}

/// A mouse button input that can be mapped to an effect.
/// `button` is 1-based like in Mac Mouse Fix (1 = primary, 2 = secondary, 3 = middle, 4/5 = side buttons).
/// `level` is the click level (1 = single, 2 = double, 3 = triple click).
struct Trigger: Codable, Hashable {
    var button: Int
    var level: Int
    var kind: TriggerKind
}

// MARK: - Effects

enum Effect: Codable, Hashable {
    // Button effects (click / hold)
    case symbolicHotKey(Int32)
    case smartZoom
    case navigateBack
    case navigateForward
    case mouseClick(button: Int)
    case keyboardShortcut(keyCode: UInt16, modifiers: UInt64)
    case systemKey(Int32)

    // Drag effects
    case dockSwipe      /// "Spaces & Mission Control" – 3-finger swipe simulation
    case scrollSwipe    /// "Scroll & Navigate"        – 2-finger swipe simulation

    // Scroll effects
    case fourFingerPinch    /// "Desktop & Launchpad"
    case spaces             /// "Move Between Spaces"
    case zoom
    case horizontal
    case rotate
    case swift
    case precise

    var isDragEffect: Bool {
        switch self { case .dockSwipe, .scrollSwipe: true; default: false }
    }
    var isScrollEffect: Bool {
        switch self {
        case .fourFingerPinch, .spaces, .zoom, .horizontal, .rotate, .swift, .precise: true
        default: false
        }
    }
}

/// Symbolic hot key identifiers used by macOS (see com.apple.symbolichotkeys.plist)
enum SymbolicHotKey {
    static let missionControl: Int32 = 32
    static let appExpose: Int32 = 33
    static let showDesktop: Int32 = 36
    static let launchpad: Int32 = 160
    static let lookUp: Int32 = 70
    static let moveLeftASpace: Int32 = 79
    static let moveRightASpace: Int32 = 81
    static let spotlight: Int32 = 64
    static let siri: Int32 = 176
    static let notificationCenter: Int32 = 163
    static let doNotDisturb: Int32 = 175
}

/// NX_KEYTYPE_* constants from IOKit/hidsystem/ev_keymap.h
enum SystemKey {
    static let soundUp: Int32 = 0
    static let soundDown: Int32 = 1
    static let brightnessUp: Int32 = 2
    static let brightnessDown: Int32 = 3
    static let mute: Int32 = 7
    static let play: Int32 = 16
    static let next: Int32 = 17
    static let previous: Int32 = 18
    static let fast: Int32 = 19
    static let rewind: Int32 = 20
    static let illuminationUp: Int32 = 21
    static let illuminationDown: Int32 = 22
}

// MARK: - Remaps

struct Remap: Codable, Hashable, Identifiable {
    var id = UUID()
    var trigger: Trigger
    var modifiers: KeyboardModifiers = []
    /// nil while the user is still choosing an effect for a freshly captured trigger. Never persisted as nil.
    var effect: Effect?
}

// MARK: - Settings

enum Smoothness: String, Codable, CaseIterable {
    case off, regular, high
}

enum ScrollSpeed: String, Codable, CaseIterable {
    case system, low, medium, high
}

struct ScrollConfig: Codable, Equatable {
    var smoothness: Smoothness = .high
    var speed: ScrollSpeed = .medium
    /// Inverts the direction relative to the macOS setting. Like in Mac Mouse Fix this is on by default,
    /// so that a mouse scrolls "traditionally" while the trackpad keeps natural scrolling.
    var reverseDirection: Bool = true
    var trackpadSimulation: Bool = true
    var preciseScrolling: Bool = false

    var preciseModifier: KeyboardModifiers = .option
    var horizontalModifier: KeyboardModifiers = .shift
    var zoomModifier: KeyboardModifiers = .command
    var swiftModifier: KeyboardModifiers = .control
}

struct GeneralConfig: Codable, Equatable {
    var enabled: Bool = true
    var showMenuBarItem: Bool = false
    /// Kill switches toggled from the menu bar item
    var buttonsEnabled: Bool = true
    var scrollingEnabled: Bool = true
    var lockPointerDuringDrag: Bool = false
    var checkForUpdates: Bool = true
    var checkForPrereleases: Bool = false
}

struct Config: Codable, Equatable {
    var general = GeneralConfig()
    var scroll = ScrollConfig()
    var remaps: [Remap] = []
    var remapsInitialized = false

    /// Remaps that actually have an effect (excludes rows that are still being edited).
    var activeRemaps: [Remap] { remaps.filter { $0.effect != nil } }

    /// Buttons that Mac Mouse Fix-style "captures" (other apps no longer see them).
    var capturedButtons: Set<Int> {
        Set(activeRemaps.filter { $0.modifiers.isEmpty }.map(\.trigger.button))
    }

    /// Whether scroll events are intercepted at all (anything that differs from plain macOS scrolling).
    var scrollingCaptured: Bool {
        scroll.smoothness != .off || scroll.speed != .system || scroll.reverseDirection
    }
}

// MARK: - Tolerant decoding
// Settings added in later versions must not make older config files unreadable: missing keys fall back to defaults.

private extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

extension GeneralConfig {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GeneralConfig()
        enabled = c.value(.enabled, d.enabled)
        showMenuBarItem = c.value(.showMenuBarItem, d.showMenuBarItem)
        buttonsEnabled = c.value(.buttonsEnabled, d.buttonsEnabled)
        scrollingEnabled = c.value(.scrollingEnabled, d.scrollingEnabled)
        lockPointerDuringDrag = c.value(.lockPointerDuringDrag, d.lockPointerDuringDrag)
        checkForUpdates = c.value(.checkForUpdates, d.checkForUpdates)
        checkForPrereleases = c.value(.checkForPrereleases, d.checkForPrereleases)
    }
}

extension ScrollConfig {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ScrollConfig()
        smoothness = c.value(.smoothness, d.smoothness)
        speed = c.value(.speed, d.speed)
        reverseDirection = c.value(.reverseDirection, d.reverseDirection)
        trackpadSimulation = c.value(.trackpadSimulation, d.trackpadSimulation)
        preciseScrolling = c.value(.preciseScrolling, d.preciseScrolling)
        preciseModifier = c.value(.preciseModifier, d.preciseModifier)
        horizontalModifier = c.value(.horizontalModifier, d.horizontalModifier)
        zoomModifier = c.value(.zoomModifier, d.zoomModifier)
        swiftModifier = c.value(.swiftModifier, d.swiftModifier)
    }
}

extension Config {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        general = c.value(.general, GeneralConfig())
        scroll = c.value(.scroll, ScrollConfig())
        remaps = c.value(.remaps, [Remap]())
        remapsInitialized = c.value(.remapsInitialized, false)
    }
}

// MARK: - Default remaps (mirrors Mac Mouse Fix's default_config.plist)

enum DefaultRemaps {
    static func threeButtons() -> [Remap] {
        [
            Remap(trigger: Trigger(button: 3, level: 1, kind: .click), effect: .symbolicHotKey(SymbolicHotKey.lookUp)),
            Remap(trigger: Trigger(button: 3, level: 1, kind: .hold), effect: .symbolicHotKey(SymbolicHotKey.showDesktop)),
            Remap(trigger: Trigger(button: 3, level: 2, kind: .click), effect: .symbolicHotKey(SymbolicHotKey.launchpad)),
            Remap(trigger: Trigger(button: 3, level: 1, kind: .drag), effect: .dockSwipe),
        ]
    }

    static func fiveButtons() -> [Remap] {
        [
            Remap(trigger: Trigger(button: 4, level: 1, kind: .click), effect: .symbolicHotKey(SymbolicHotKey.lookUp)),
            Remap(trigger: Trigger(button: 4, level: 1, kind: .scroll), effect: .fourFingerPinch),
            Remap(trigger: Trigger(button: 4, level: 1, kind: .drag), effect: .dockSwipe),
            Remap(trigger: Trigger(button: 5, level: 1, kind: .click), effect: .smartZoom),
            Remap(trigger: Trigger(button: 5, level: 1, kind: .scroll), effect: .zoom),
            Remap(trigger: Trigger(button: 5, level: 1, kind: .drag), effect: .scrollSwipe),
        ]
    }

    /// Compares remap sets ignoring ids/order.
    static func sameRemaps(_ a: [Remap], _ b: [Remap]) -> Bool {
        func key(_ r: Remap) -> String { "\(r.trigger)|\(r.modifiers.rawValue)|\(String(describing: r.effect))" }
        return Set(a.map(key)) == Set(b.map(key))
    }
}
