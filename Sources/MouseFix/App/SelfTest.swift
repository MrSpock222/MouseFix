import Foundation
import CoreGraphics

/// `MouseFix --selftest` feeds synthetic mouse events into the engine and checks which effects it triggers.
/// Nothing is posted to the system while it runs.
enum SelfTest {
    private static var log: [String] = []
    private static let lock = NSLock()

    private static func record(_ s: String) { lock.lock(); log.append(s); lock.unlock() }
    private static func takeLog() -> [String] { lock.lock(); defer { log.removeAll(); lock.unlock() }; return log }

    private static func send(_ type: CGEventType, button: Int, dx: Double = 0, dy: Double = 0,
                             flags: CGEventFlags = [], scroll: Int32 = 0) -> Bool {
        let event: CGEvent
        if type == .scrollWheel {
            event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: scroll, wheel2: 0, wheel3: 0)!
        } else {
            event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: 300, y: 300),
                            mouseButton: CGMouseButton(rawValue: UInt32(button - 1)) ?? .center)!
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button - 1))
            event.setDoubleValueField(.mouseEventDeltaX, value: dx)
            event.setDoubleValueField(.mouseEventDeltaY, value: dy)
        }
        event.flags = flags
        var swallowed = false
        let done = DispatchSemaphore(value: 0)
        Engine.shared.perform {
            swallowed = Engine.shared.process(type: type, event: event)
            done.signal()
        }
        done.wait()
        return swallowed
    }

    private static func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    static func run() -> Int32 {
        Actions.testSink = { record("effect:\($0.title)") }
        EventOutput.testSink = { record("post:\($0.type.rawValue)") }

        Engine.shared.start()
        var config = Config()
        config.remaps = DefaultRemaps.threeButtons()
            + [Remap(trigger: Trigger(button: 4, level: 1, kind: .scroll), effect: .zoom)]
        config.scroll.smoothness = .off
        Engine.shared.apply(config)
        wait(0.05)

        var failures = 0
        func check(_ name: String, _ condition: Bool, _ detail: [String]) {
            print(condition ? "✓ \(name)" : "✗ \(name)   log: \(detail)")
            if !condition { failures += 1 }
        }

        let lookUp = "effect:" + Effect.symbolicHotKey(SymbolicHotKey.lookUp).title
        let desktop = "effect:" + Effect.symbolicHotKey(SymbolicHotKey.showDesktop).title
        let launchpad = "effect:" + Effect.symbolicHotKey(SymbolicHotKey.launchpad).title

        // 1. Single click (waits for a possible double click first)
        _ = takeLog()
        let s1 = send(.otherMouseDown, button: 3)
        _ = send(.otherMouseUp, button: 3)
        wait(0.1)
        let early = takeLog()
        wait(0.35)
        var l = takeLog()
        check("Click → Look Up (after double-click window)", s1 && early.isEmpty && l == [lookUp], early + l)

        // 2. Double click
        _ = send(.otherMouseDown, button: 3); _ = send(.otherMouseUp, button: 3)
        wait(0.08)
        _ = send(.otherMouseDown, button: 3); _ = send(.otherMouseUp, button: 3)
        wait(0.05)
        l = takeLog()
        wait(0.4)
        l += takeLog()
        check("Double click → Launchpad only", l == [launchpad], l)

        // 3. Hold
        _ = send(.otherMouseDown, button: 3)
        wait(0.4)
        _ = send(.otherMouseUp, button: 3)
        wait(0.4)
        l = takeLog()
        check("Hold → Show Desktop only", l == [desktop], l)

        // 4. Click and drag → dock swipe events, no click effect
        _ = send(.otherMouseDown, button: 3)
        for _ in 0..<6 { _ = send(.otherMouseDragged, button: 3, dx: 5) }
        _ = send(.otherMouseUp, button: 3)
        wait(0.4)
        l = takeLog()
        check("Drag → gesture events, no click/hold effect",
              !l.contains(where: { $0.hasPrefix("effect:") }) && l.contains(where: { $0.hasPrefix("post:") }), l)
        wait(0.6) // let dock swipe re-sends finish
        _ = takeLog()

        // 5. Unmapped buttons pass through untouched
        let left = send(.leftMouseDown, button: 1); _ = send(.leftMouseUp, button: 1)
        let b5 = send(.otherMouseDown, button: 5); _ = send(.otherMouseUp, button: 5)
        wait(0.35)
        l = takeLog()
        check("Left click & unmapped button 5 pass through", !left && !b5 && l.isEmpty, l)

        // 6. Click and scroll with button 4 → zoom, and no synthetic click on release
        _ = send(.otherMouseDown, button: 4)
        let sc = send(.scrollWheel, button: 0, scroll: 1)
        _ = send(.otherMouseUp, button: 4)
        wait(0.4)
        l = takeLog()
        check("Button 4 + scroll → zoom gesture, no click", sc && !l.isEmpty && !l.contains(where: { $0.hasPrefix("effect:") }), l)

        // 7. Button 4 click (only scroll mapped) → original click is replayed
        _ = send(.otherMouseDown, button: 4); _ = send(.otherMouseUp, button: 4)
        wait(0.1)
        l = takeLog()
        check("Button 4 click without click mapping → replayed as button click", l.count == 2 && l.allSatisfy { $0.hasPrefix("post:") }, l)

        // 8. Smooth scrolling produces several frames for one tick
        config.scroll.smoothness = .high
        Engine.shared.apply(config)
        wait(0.05)
        _ = takeLog()
        _ = send(.scrollWheel, button: 0, scroll: -1)
        wait(0.6)
        l = takeLog()
        check("Smooth scroll: one tick → many frames (\(l.count) events)", l.count > 5, Array(l.prefix(5)))

        // 9. Version comparison used by "Check for Updates"
        let versionCases: [(String, String, Int)] = [
            ("v1.1.0", "1.0.0", 1), ("1.0.0", "1.0", 0), ("1.0.10", "1.0.9", 1),
            ("3.1.0-Beta-1", "3.1.0", -1), ("3.1.0", "3.1.0-Beta-1", 1), ("3.1.0-Beta-2", "3.1.0-Beta-1", 1),
            ("2.2.6", "3.0.8", -1),
        ]
        let wrong = versionCases.filter { Updater.compare($0.0, $0.1) != $0.2 }
        check("Version comparison (\(versionCases.count) cases)", wrong.isEmpty, wrong.map { "\($0.0) vs \($0.1)" })

        print(failures == 0 ? "All self-tests passed." : "\(failures) self-test(s) failed.")
        return failures == 0 ? 0 : 1
    }
}
