import Foundation
import CoreGraphics

/// Turns raw mouse button events into triggers (click / double click / hold / drag / scroll) and executes the mapped effects.
/// Engine thread only.
final class ButtonHandler {
    private var engine: Engine { Engine.shared }

    /// State of one "click cycle" – a sequence of presses of the same button in quick succession.
    private struct Cycle {
        var button: Int
        var level: Int
        var modifiers: KeyboardModifiers
        var remaps: [Remap]
        var isDown = true
        /// A hold / drag / scroll effect has fired during the current press – the release must not produce a click.
        var consumed = false
        var downLocation: CGPoint
        var holdTimer: Timer?
        /// Running while we wait whether the user clicks again (to detect double / triple clicks).
        var releaseTimer: Timer?
    }

    private var cycle: Cycle?

    /// Separate state while capturing a new trigger in the "+" field.
    private struct Capture {
        var button: Int
        var level: Int
        var modifiers: KeyboardModifiers
        var isDown = true
        var reported = false
        var offset = CGVector.zero
        var holdTimer: Timer?
        var releaseTimer: Timer?
    }
    private var capture: Capture?

    // MARK: Helpers

    private static func buttonNumber(_ event: CGEvent) -> Int {
        Int(event.getIntegerValueField(.mouseEventButtonNumber)) + 1
    }

    private func effect(_ remaps: [Remap], level: Int, kind: TriggerKind) -> Effect? {
        remaps.first { $0.trigger.level == level && $0.trigger.kind == kind }?.effect
    }

    private func hasTriggers(_ remaps: [Remap], level: Int) -> Bool {
        remaps.contains { $0.trigger.level == level }
    }

    func reset() {
        cycle?.holdTimer?.invalidate()
        cycle?.releaseTimer?.invalidate()
        cycle = nil
        capture?.holdTimer?.invalidate()
        capture?.releaseTimer?.invalidate()
        capture = nil
    }

    /// If a click is waiting for a possible double click, resolve it right now.
    private func flushPendingClick() {
        guard let c = cycle, !c.isDown, let timer = c.releaseTimer else { return }
        timer.invalidate()
        resolveRelease(c)
        cycle = nil
    }

    /// Fires the click effect for a finished cycle, or replays the original click if nothing is mapped.
    private func resolveRelease(_ c: Cycle) {
        if let click = effect(c.remaps, level: c.level, kind: .click) {
            Actions.execute(click)
        } else {
            // Nothing mapped to this click level – behave like the unmodified button.
            for i in 1...c.level {
                EventOutput.postMouseButton(c.button, down: true, clickState: Int64(i))
                EventOutput.postMouseButton(c.button, down: false, clickState: Int64(i))
            }
        }
    }

    // MARK: Button down

    func handleDown(_ event: CGEvent) -> Bool {
        let button = Self.buttonNumber(event)
        let modifiers = KeyboardModifiers(flags: event.flags)

        if engine.addModeActive {
            return captureDown(button: button, modifiers: modifiers)
        }
        guard engine.buttonsActive else { return false }

        let remaps = engine.config.activeRemaps.filter { $0.trigger.button == button && $0.modifiers == modifiers }
        if remaps.isEmpty {
            flushPendingClick()
            return false
        }

        var level = 1
        if let c = cycle, c.button == button, !c.isDown, c.modifiers == modifiers, c.releaseTimer != nil, c.level < 3 {
            c.releaseTimer?.invalidate()
            level = c.level + 1
        } else {
            flushPendingClick()
            cycle?.holdTimer?.invalidate()
        }

        var c = Cycle(button: button, level: level, modifiers: modifiers, remaps: remaps, downLocation: event.location)

        if effect(remaps, level: level, kind: .hold) != nil {
            c.holdTimer = engine.after(engine.holdDelay) { [weak self] in self?.fireHold() }
        }
        if let dragEffect = effect(remaps, level: level, kind: .drag) {
            engine.drag.prepare(button: button, effect: dragEffect, origin: event.location,
                                lockPointer: engine.config.general.lockPointerDuringDrag)
        }
        cycle = c
        return true
    }

    private func fireHold() {
        guard var c = cycle, c.isDown, !c.consumed,
              let hold = effect(c.remaps, level: c.level, kind: .hold) else { return }
        c.consumed = true
        c.holdTimer = nil
        cycle = c
        engine.drag.cancelPending()
        Actions.execute(hold)
    }

    // MARK: Button up

    func handleUp(_ event: CGEvent) -> Bool {
        let button = Self.buttonNumber(event)

        if capture != nil {
            return captureUp(button: button)
        }
        guard var c = cycle, c.button == button, c.isDown else { return false }

        c.isDown = false
        c.holdTimer?.invalidate()
        c.holdTimer = nil

        if engine.drag.isActive {
            engine.drag.end(cancel: false)
            c.consumed = true
        } else {
            engine.drag.cancelPending()
        }

        if c.consumed {
            cycle = nil
            return true
        }

        if c.level < 3 && hasTriggers(c.remaps, level: c.level + 1) {
            // Wait – the user might be about to double / triple click
            c.releaseTimer = engine.after(engine.clickWindow) { [weak self] in
                guard let self, let pending = self.cycle, !pending.isDown else { return }
                self.cycle = nil
                self.resolveRelease(pending)
            }
            cycle = c
        } else {
            cycle = nil
            resolveRelease(c)
        }
        return true
    }

    // MARK: Drag

    func handleDragged(_ event: CGEvent) -> Bool {
        let button = Self.buttonNumber(event)

        if capture != nil {
            return captureDragged(button: button, event: event)
        }
        guard var c = cycle, c.button == button, c.isDown else { return false }

        guard engine.drag.isPendingOrActive else { return false }
        let wasActive = engine.drag.isActive
        let swallow = engine.drag.handleDragged(event)
        if !wasActive && engine.drag.isActive {
            c.consumed = true
            c.holdTimer?.invalidate()
            c.holdTimer = nil
            cycle = c
        }
        return swallow
    }

    // MARK: Scroll (called by ScrollHandler)

    /// Returns the scroll effect for the button that is currently held down, if any, and marks the press as used.
    func activeScrollEffect() -> Effect? {
        guard var c = cycle, c.isDown, let e = effect(c.remaps, level: c.level, kind: .scroll) else { return nil }
        if !c.consumed {
            c.consumed = true
            c.holdTimer?.invalidate()
            c.holdTimer = nil
            cycle = c
            engine.drag.cancelPending()
        }
        return e
    }

    /// While capturing in add mode, scrolling with a held button creates a scroll trigger.
    func captureScroll() -> Bool {
        guard let cap = capture, cap.isDown else { return false }
        if !cap.reported { report(.scroll) }
        return true
    }

    // MARK: Add mode capture

    private func captureDown(button: Int, modifiers: KeyboardModifiers) -> Bool {
        // Plain left / right clicks keep working normally so the UI stays usable
        if button <= 2 && modifiers.isEmpty { return false }

        var level = 1
        if let cap = capture, cap.button == button, !cap.isDown, !cap.reported, cap.releaseTimer != nil, cap.level < 3 {
            cap.releaseTimer?.invalidate()
            level = cap.level + 1
        } else {
            capture?.holdTimer?.invalidate()
            capture?.releaseTimer?.invalidate()
        }
        var cap = Capture(button: button, level: level, modifiers: modifiers)
        cap.holdTimer = engine.after(engine.holdDelay + 0.05) { [weak self] in
            guard let self, let c = self.capture, c.isDown, !c.reported else { return }
            self.report(.hold)
        }
        capture = cap
        return true
    }

    private func captureDragged(button: Int, event: CGEvent) -> Bool {
        guard var cap = capture, cap.button == button, cap.isDown else { return false }
        if cap.reported { return true }
        cap.offset.dx += event.getDoubleValueField(.mouseEventDeltaX)
        cap.offset.dy += event.getDoubleValueField(.mouseEventDeltaY)
        capture = cap
        if max(abs(cap.offset.dx), abs(cap.offset.dy)) > 7 { report(.drag) }
        return true
    }

    private func captureUp(button: Int) -> Bool {
        guard var cap = capture, cap.button == button else { return false }
        cap.isDown = false
        cap.holdTimer?.invalidate()
        cap.holdTimer = nil
        if cap.reported {
            capture = nil
            return true
        }
        if cap.level >= 3 {
            capture = cap
            report(.click)
            capture = nil
            return true
        }
        cap.releaseTimer = engine.after(engine.clickWindow) { [weak self] in
            guard let self, let c = self.capture, !c.isDown, !c.reported else { return }
            self.report(.click)
            self.capture = nil
        }
        capture = cap
        return true
    }

    private func report(_ kind: TriggerKind) {
        guard var cap = capture else { return }
        cap.reported = true
        cap.holdTimer?.invalidate()
        cap.holdTimer = nil
        capture = cap
        engine.reportAddModeCapture(Trigger(button: cap.button, level: cap.level, kind: kind), cap.modifiers)
    }
}
