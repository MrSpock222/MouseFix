import Foundation
import CoreGraphics
import QuartzCore
import CMouseFixPrivate

/// "Click and Drag" effects:
/// - Spaces & Mission Control (3-finger swipe simulation)
/// - Scroll & Navigate (2-finger swipe simulation, incl. momentum)
/// Engine thread only.
final class DragHandler {
    private enum State { case idle, pending, active }

    private var state = State.idle
    private var effect: Effect = .dockSwipe
    private var button = 0
    private var origin = CGPoint.zero
    private var offset = CGVector.zero
    private var horizontalAxis = true
    private var natural = true
    private var firstOutput = true
    private var lockPointer = false
    private var freezing = false
    private var screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private var horizontalScale = 1.0 / 1500
    private var savedSuppressionInterval: CFTimeInterval = 0.25
    private var samples: [(t: CFTimeInterval, dx: Double, dy: Double)] = []

    /// Pixels the mouse has to move before the drag effect kicks in.
    private let threshold = 7.0

    var isActive: Bool { state == .active }
    var isPendingOrActive: Bool { state != .idle }

    func prepare(button: Int, effect: Effect, origin: CGPoint, lockPointer: Bool) {
        if state == .active { end(cancel: true) }
        self.state = .pending
        self.button = button
        self.effect = effect
        self.origin = origin
        self.offset = .zero
        self.lockPointer = lockPointer
    }

    func cancelPending() {
        if state == .pending { state = .idle }
    }

    /// Returns true if the event should be swallowed.
    func handleDragged(_ event: CGEvent) -> Bool {
        let dx = event.getDoubleValueField(.mouseEventDeltaX)
        let dy = event.getDoubleValueField(.mouseEventDeltaY)

        switch state {
        case .idle:
            return false
        case .pending:
            offset.dx += dx
            offset.dy += dy
            if max(abs(offset.dx), abs(offset.dy)) > threshold {
                activate()
                output(dx: offset.dx, dy: offset.dy)
            }
            return true
        case .active:
            output(dx: dx, dy: dy)
            return true
        }
    }

    private func activate() {
        state = .active
        firstOutput = true
        natural = SystemSettings.naturalScrolling
        screen = SystemSettings.displayBounds(at: origin)
        samples.removeAll()
        Engine.shared.scroll.momentum.stop()

        if effect == .dockSwipe {
            horizontalAxis = abs(offset.dx) >= abs(offset.dy)
            // Makes horizontal swipes follow the pointer exactly (values from Mac Mouse Fix)
            let spaces = Int(MFNumberOfSpaces())
            let originOffsetForOneSpace = spaces <= 1 ? 2.0 : 1.0 + 1.0 / Double(spaces - 1)
            horizontalScale = originOffsetForOneSpace / (screen.width + 63)
        }

        freezing = effect == .scrollSwipe || lockPointer
        if freezing { startFreeze() }
    }

    private func output(dx rawDX: Double, dy rawDY: Double) {
        var dx = rawDX, dy = rawDY
        if !natural { dx = -dx; dy = -dy }
        let phase: HIDPhase = firstOutput ? .began : .changed

        switch effect {
        case .dockSwipe:
            if horizontalAxis {
                TouchSimulator.postDockSwipe(delta: -dx * horizontalScale, type: .horizontal, phase: phase, inverted: natural)
            } else {
                TouchSimulator.postDockSwipe(delta: dy / screen.height, type: .vertical, phase: phase, inverted: natural)
            }
        case .scrollSwipe:
            TouchSimulator.postGestureScroll(dx: dx, dy: dy, phase: phase, momentumPhase: .none, inverted: natural)
            let now = CACurrentMediaTime()
            samples.append((now, dx, dy))
            samples.removeAll { now - $0.t > 0.1 }
        default:
            break
        }
        firstOutput = false

        if freezing { CGWarpMouseCursorPosition(origin) }
    }

    func end(cancel: Bool) {
        defer { state = .idle }
        guard state == .active else { return }

        switch effect {
        case .dockSwipe:
            TouchSimulator.postDockSwipe(delta: 0, type: horizontalAxis ? .horizontal : .vertical,
                                         phase: cancel ? .cancelled : .ended, inverted: natural)
        case .scrollSwipe:
            TouchSimulator.postGestureScroll(dx: 0, dy: 0, phase: .ended, momentumPhase: .none, inverted: natural)
            if !cancel {
                let v = exitVelocity()
                Engine.shared.scroll.momentum.start(velocity: v, inverted: natural)
            }
        default:
            break
        }

        if freezing { stopFreeze() }
        freezing = false
    }

    private func exitVelocity() -> CGVector {
        let now = CACurrentMediaTime()
        let recent = samples.filter { now - $0.t < 0.08 }
        guard let first = recent.first, recent.count >= 2 else { return .zero }
        let duration = max(now - first.t, 1.0 / 120)
        let sx = recent.reduce(0) { $0 + $1.dx }
        let sy = recent.reduce(0) { $0 + $1.dy }
        return CGVector(dx: sx / duration, dy: sy / duration)
    }

    // MARK: Pointer freeze

    private func startFreeze() {
        if let source = CGEventSource(stateID: .combinedSessionState) {
            savedSuppressionInterval = source.localEventsSuppressionInterval
            // Repeatedly warping only stops the cursor if local events are suppressed for a short time
            source.localEventsSuppressionInterval = 0.07
        }
        CGWarpMouseCursorPosition(origin)
    }

    private func stopFreeze() {
        if let source = CGEventSource(stateID: .combinedSessionState) {
            source.localEventsSuppressionInterval = savedSuppressionInterval
        }
    }
}
