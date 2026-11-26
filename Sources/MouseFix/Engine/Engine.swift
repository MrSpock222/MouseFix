import Foundation
import CoreGraphics
import ApplicationServices

/// Owns the event tap and all input processing. Everything in here runs on one dedicated thread
/// ("engine thread") with its own run loop, so the UI can never stall mouse input.
final class Engine {
    static let shared = Engine()

    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?

    /// Engine-thread copy of the configuration.
    private(set) var config = Config()
    private var accessibilityGranted = false
    private(set) var addModeActive = false

    let buttons = ButtonHandler()
    let drag = DragHandler()
    let scroll = ScrollHandler()

    /// Called on the main thread when the user performs a mouse input while hovering the "+" field.
    var onAddModeCapture: ((Trigger, KeyboardModifiers) -> Void)?

    /// Time window to wait for a further click before treating a click as final.
    let clickWindow: TimeInterval = 0.28
    let holdDelay: TimeInterval = 0.25

    private init() {}

    // MARK: Thread

    func start() {
        guard thread == nil else { return }
        let ready = DispatchSemaphore(value: 0)
        let t = Thread { [weak self] in
            self?.runLoop = CFRunLoopGetCurrent()
            // A port keeps the run loop alive even when there is no event tap
            RunLoop.current.add(NSMachPort(), forMode: .default)
            ready.signal()
            while true {
                autoreleasepool { _ = RunLoop.current.run(mode: .default, before: .distantFuture) }
            }
        }
        t.name = "MouseFix.Engine"
        t.qualityOfService = .userInteractive
        thread = t
        t.start()
        ready.wait()
    }

    var isOnEngineThread: Bool { Thread.current == thread }

    /// Runs `block` on the engine thread.
    func perform(_ block: @escaping () -> Void) {
        guard let runLoop else { return }
        if isOnEngineThread { block(); return }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue, block)
        CFRunLoopWakeUp(runLoop)
    }

    /// Schedules a one-shot timer on the engine run loop. Must be called on the engine thread.
    @discardableResult
    func after(_ delay: TimeInterval, _ block: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: delay, repeats: false) { _ in block() }
        if let runLoop { CFRunLoopAddTimer(runLoop, timer, .commonModes) }
        return timer
    }

    /// Repeating timer on the engine run loop. Must be called on the engine thread.
    func repeating(_ interval: TimeInterval, _ block: @escaping (Timer) -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true, block: block)
        timer.tolerance = 0
        if let runLoop { CFRunLoopAddTimer(runLoop, timer, .commonModes) }
        return timer
    }

    // MARK: Configuration

    func apply(_ newConfig: Config) {
        perform {
            self.config = newConfig
            self.buttons.reset()
            self.updateTap()
        }
    }

    func setAccessibilityGranted(_ granted: Bool) {
        perform {
            self.accessibilityGranted = granted
            self.updateTap()
        }
    }

    func setAddMode(_ active: Bool) {
        perform {
            guard self.addModeActive != active else { return }
            self.addModeActive = active
            self.buttons.reset()
            self.updateTap()
        }
    }

    /// Engine thread.
    func reportAddModeCapture(_ trigger: Trigger, _ modifiers: KeyboardModifiers) {
        DispatchQueue.main.async { self.onAddModeCapture?(trigger, modifiers) }
    }

    var buttonsActive: Bool { config.general.enabled && config.general.buttonsEnabled }
    var scrollingActive: Bool { config.general.enabled && config.general.scrollingEnabled }

    // MARK: Event tap

    private func updateTap() {
        let wanted = accessibilityGranted && (config.general.enabled || addModeActive)
        if wanted && tap == nil {
            createTap()
        } else if !wanted && tap != nil {
            destroyTap()
        }
    }

    private func createTap() {
        let types: [CGEventType] = [
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp,
            .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
            .scrollWheel,
        ]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let engine = Unmanaged<Engine>.fromOpaque(userInfo).takeUnretainedValue()
            return engine.handle(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            NSLog("MouseFix: could not create event tap (accessibility permission missing?)")
            return
        }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        tapSource = source
        CFRunLoopAddSource(runLoop, source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func destroyTap() {
        buttons.reset()
        drag.end(cancel: true)
        scroll.stop()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(runLoop, tapSource, .commonModes) }
        tap = nil
        tapSource = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        if EventOutput.isOwnEvent(event) { return pass }
        return process(type: type, event: event) ? nil : pass
    }

    /// Routes one input event. Returns true if it should be swallowed. Engine thread only.
    func process(type: CGEventType, event: CGEvent) -> Bool {
        let swallow: Bool
        switch type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            swallow = buttons.handleDown(event)
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            swallow = buttons.handleUp(event)
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            swallow = buttons.handleDragged(event)
        case .scrollWheel:
            swallow = scroll.handle(event)
        default:
            swallow = false
        }
        return swallow
    }
}

// MARK: - System settings helpers

enum SystemSettings {
    /// macOS "natural scrolling" setting. Missing key means natural (the default).
    static var naturalScrolling: Bool {
        // UserDefaults.standard also searches NSGlobalDomain
        (UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool) ?? true
    }

    /// Bounds of the display the pointer is on.
    static func displayBounds(at point: CGPoint) -> CGRect {
        var display: CGDirectDisplayID = 0
        var count: UInt32 = 0
        if CGGetDisplaysWithPoint(point, 1, &display, &count) == .success, count > 0 {
            return CGDisplayBounds(display)
        }
        return CGDisplayBounds(CGMainDisplayID())
    }
}
