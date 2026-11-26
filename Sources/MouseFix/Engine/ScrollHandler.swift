import Foundation
import CoreGraphics
import QuartzCore
import CMouseFixPrivate

/// Momentum ("inertia") scrolling after a trackpad-like gesture ends. Engine thread only.
final class Momentum {
    private var timer: Timer?
    private var velocity = CGVector.zero
    private var inverted = false
    private var first = true
    private var lastTime: CFTimeInterval = 0
    private var friction = 2.8          // 1/s – exponential decay rate
    private let stopSpeed = 25.0        // px/s

    var isRunning: Bool { timer != nil }

    func start(velocity: CGVector, inverted: Bool, friction: Double = 2.8) {
        stop()
        self.inverted = inverted
        self.friction = friction
        guard hypot(velocity.dx, velocity.dy) > stopSpeed * 3 else {
            // Tell apps explicitly that there is no momentum (otherwise some apps start their own)
            TouchSimulator.postGestureScroll(dx: 0, dy: 0, phase: .undefined, momentumPhase: .end, inverted: inverted)
            return
        }
        self.velocity = velocity
        first = true
        lastTime = CACurrentMediaTime()
        timer = Engine.shared.repeating(1.0 / 120) { [weak self] _ in self?.tick() }
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(now - lastTime, 0.05)
        lastTime = now
        let decay = exp(-friction * dt)
        velocity = CGVector(dx: velocity.dx * decay, dy: velocity.dy * decay)

        if hypot(velocity.dx, velocity.dy) < stopSpeed {
            stop()
            return
        }
        TouchSimulator.postGestureScroll(dx: velocity.dx * dt, dy: velocity.dy * dt, phase: .undefined,
                                         momentumPhase: first ? .begin : .continue, inverted: inverted)
        first = false
    }

    func stop() {
        guard let timer else { return }
        timer.invalidate()
        self.timer = nil
        TouchSimulator.postGestureScroll(dx: 0, dy: 0, phase: .undefined, momentumPhase: .end, inverted: inverted)
    }
}

/// Smooth scrolling, scroll speed / acceleration, reverse direction and all scroll modifications. Engine thread only.
final class ScrollHandler {
    let momentum = Momentum()

    private enum Output: Equatable {
        case scroll(gesture: Bool)
        case zoom
        case rotate
        case spaces
        case pinch
    }

    // Current scroll "session" (from first tick until the animation has settled)
    private var output: Output?
    private var outputFlags: CGEventFlags = []
    private var outputInverted = false
    private var remaining = CGVector.zero
    private var tau = 0.1
    private var instant = false
    private var began = false
    private var inMomentumTail = false
    private var tailBegan = false
    private var frameTimer: Timer?
    private var endTimer: Timer?
    private var lastFrameTime: CFTimeInterval = 0
    private var natural = true

    // Tick history for acceleration
    private var lastTickTime: CFTimeInterval = 0
    private var lastDirection = 0
    private var consecutiveTicks = 0

    private var engine: Engine { Engine.shared }

    // MARK: Input

    func handle(_ event: CGEvent) -> Bool {
        if engine.addModeActive && engine.buttons.captureScroll() { return true }

        // Trackpads and Magic Mice already produce smooth, gesture-based scrolling
        if event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0 { return false }

        let buttonEffect = engine.buttonsActive ? engine.buttons.activeScrollEffect() : nil
        guard buttonEffect != nil || engine.scrollingActive else { return false }

        let cfg = engine.config.scroll
        let keyboardEffect = buttonEffect == nil ? keyboardModification(event.flags, cfg) : nil
        let effect = buttonEffect ?? keyboardEffect

        let lineY = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let lineX = event.getIntegerValueField(.scrollWheelEventDeltaAxis2)
        if lineX == 0 && lineY == 0 { return false }

        if effect == nil && cfg.smoothness == .off && cfg.speed == .system && !cfg.reverseDirection {
            return false // nothing to do – let macOS handle it
        }

        let vertical = lineY != 0
        let eventInverted = MFCGEventGetInt(event, 137) != 0
        let lineValue = vertical ? lineY : lineX
        let eventSign = lineValue > 0 ? 1 : -1
        /// Direction of the physical wheel, independent of the macOS natural scrolling setting (+1 = away from user / left)
        let physicalSign = eventInverted ? -eventSign : eventSign

        // Acceleration bookkeeping
        let now = CACurrentMediaTime()
        let interval = lastTickTime == 0 ? 1.0 : now - lastTickTime
        lastTickTime = now
        if physicalSign == lastDirection && interval < 0.15 { consecutiveTicks += 1 } else { consecutiveTicks = 0 }
        lastDirection = physicalSign

        let pointValue = Double(abs(vertical ? event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
                                             : event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)))
        let px = pixelsPerTick(cfg: cfg, effect: effect, interval: interval,
                               systemPixels: pointValue > 0 ? pointValue : Double(abs(lineValue)) * 10)

        // Decide where the input goes
        let newOutput: Output
        switch effect {
        case .zoom: newOutput = .zoom
        case .rotate: newOutput = .rotate
        case .spaces: newOutput = .spaces
        case .fourFingerPinch: newOutput = .pinch
        default: newOutput = .scroll(gesture: cfg.smoothness == .high && cfg.trackpadSimulation)
        }

        // A new tick during the momentum tail starts a new gesture (like touching a trackpad during momentum)
        var carry = CGVector.zero
        if output == newOutput && inMomentumTail {
            carry = remaining
            finishSession()
        }
        if output != nil && output != newOutput { finishSession() }
        momentum.stop()

        if output == nil {
            output = newOutput
            began = false
            inMomentumTail = false
            tailBegan = false
            remaining = carry
            natural = SystemSettings.naturalScrolling
        }
        outputInverted = eventInverted != cfg.reverseDirection
        outputFlags = keyboardEffect != nil ? [] : event.flags

        // Smoothness
        switch cfg.smoothness {
        case .off: instant = true
        case .regular: instant = false; tau = 0.05
        case .high: instant = false; tau = effect == .swift ? 0.16 : 0.11
        }

        // Build the delta vector for this tick
        var delta = CGVector.zero
        switch newOutput {
        case .scroll:
            let sign = Double(eventSign) * (cfg.reverseDirection ? -1 : 1)
            if effect == .horizontal || !vertical {
                delta.dx = sign * px
            } else {
                delta.dy = sign * px
            }
        default:
            // Gestures use the physical wheel direction: up = zoom in / Launchpad / left Space
            delta.dy = Double(physicalSign) * px
        }

        if instant {
            emit(delta)
            scheduleInstantEnd()
        } else {
            remaining.dx += delta.dx
            remaining.dy += delta.dy
            startFrames()
        }
        return true
    }

    private func keyboardModification(_ flags: CGEventFlags, _ cfg: ScrollConfig) -> Effect? {
        let mods = KeyboardModifiers(flags: flags)
        guard !mods.isEmpty else { return nil }
        if !cfg.preciseModifier.isEmpty && mods == cfg.preciseModifier { return .precise }
        if !cfg.horizontalModifier.isEmpty && mods == cfg.horizontalModifier { return .horizontal }
        if !cfg.zoomModifier.isEmpty && mods == cfg.zoomModifier { return .zoom }
        if !cfg.swiftModifier.isEmpty && mods == cfg.swiftModifier { return .swift }
        return nil
    }

    private func pixelsPerTick(cfg: ScrollConfig, effect: Effect?, interval: Double, systemPixels: Double) -> Double {
        let tickRate = 1.0 / max(interval, 0.01)
        let accel = min(max((tickRate - 6) / 34, 0), 1) // 0 for slow ticks, 1 for very fast ones

        if effect == .precise {
            return 5 + 7 * accel
        }

        var px: Double
        if cfg.speed == .system {
            px = systemPixels
        } else {
            let base: Double, maxMultiplier: Double
            switch cfg.speed {
            case .low:    base = 28; maxMultiplier = 3.0
            case .high:   base = 72; maxMultiplier = 5.0
            default:      base = 46; maxMultiplier = 4.0
            }
            px = base * (1 + (maxMultiplier - 1) * pow(accel, 1.3))
            if cfg.preciseScrolling && interval > 0.2 {
                px = base * 0.3 // moving the wheel slowly scrolls precisely
            }
        }

        // "Fast scroll": keep flicking the wheel to go faster and faster
        if consecutiveTicks > 10 {
            px *= min(3.0, 1 + Double(consecutiveTicks - 10) * 0.06)
        }
        if effect == .swift { px *= 3.5 }
        return px
    }

    // MARK: Animation

    private func startFrames() {
        endTimer?.invalidate()
        endTimer = nil
        guard frameTimer == nil else { return }
        lastFrameTime = CACurrentMediaTime()
        frameTimer = engine.repeating(1.0 / 120) { [weak self] _ in self?.frame() }
        frame()
    }

    private func frame() {
        let now = CACurrentMediaTime()
        let dt = min(max(now - lastFrameTime, 1.0 / 240), 0.05)
        lastFrameTime = now

        let factor = 1 - exp(-dt / tau)
        var step = CGVector(dx: remaining.dx * factor, dy: remaining.dy * factor)
        if abs(remaining.dx) < 0.8 && abs(remaining.dy) < 0.8 {
            step = remaining
        }
        remaining.dx -= step.dx
        remaining.dy -= step.dy

        // On "High" with trackpad simulation, the glide after the last tick is sent as momentum like a real trackpad does
        if output == .scroll(gesture: true), began, !inMomentumTail, now - lastTickTime > 0.07 {
            TouchSimulator.postGestureScroll(dx: 0, dy: 0, phase: .ended, momentumPhase: .none,
                                             inverted: outputInverted, flags: outputFlags)
            inMomentumTail = true
        }

        if step.dx != 0 || step.dy != 0 { emit(step) }

        if remaining.dx == 0 && remaining.dy == 0 {
            frameTimer?.invalidate()
            frameTimer = nil
            finishSession()
        }
    }

    private func scheduleInstantEnd() {
        endTimer?.invalidate()
        endTimer = engine.after(0.25) { [weak self] in self?.finishSession() }
    }

    // MARK: Output

    private func emit(_ d: CGVector) {
        guard let output else { return }
        let phase: HIDPhase = began ? .changed : .began

        switch output {
        case .scroll(let gesture):
            if gesture {
                if inMomentumTail {
                    TouchSimulator.postGestureScroll(dx: d.dx, dy: d.dy, phase: .undefined,
                                                     momentumPhase: tailBegan ? .continue : .begin,
                                                     inverted: outputInverted, flags: outputFlags)
                    tailBegan = true
                } else {
                    TouchSimulator.postGestureScroll(dx: d.dx, dy: d.dy, phase: phase, momentumPhase: .none,
                                                     inverted: outputInverted, flags: outputFlags)
                }
            } else {
                TouchSimulator.postGestureScroll(dx: d.dx, dy: d.dy, phase: .undefined, momentumPhase: .none,
                                                 inverted: outputInverted, withGesture: false, flags: outputFlags)
            }
        case .zoom:
            TouchSimulator.postMagnification(d.dy * 0.0028, phase: phase)
        case .rotate:
            TouchSimulator.postRotation(d.dy * 0.12, phase: phase)
        case .spaces:
            TouchSimulator.postDockSwipe(delta: -d.dy / 400, type: .horizontal, phase: phase, inverted: natural)
        case .pinch:
            TouchSimulator.postDockSwipe(delta: d.dy / 400, type: .pinch, phase: phase, inverted: natural)
        }
        began = true
    }

    private func finishSession() {
        endTimer?.invalidate()
        endTimer = nil
        frameTimer?.invalidate()
        frameTimer = nil

        if let output, began {
            switch output {
            case .scroll(let gesture):
                if gesture {
                    if inMomentumTail {
                        TouchSimulator.postGestureScroll(dx: 0, dy: 0, phase: .undefined, momentumPhase: .end,
                                                         inverted: outputInverted, flags: outputFlags)
                    } else {
                        TouchSimulator.postGestureScroll(dx: 0, dy: 0, phase: .ended, momentumPhase: .none,
                                                         inverted: outputInverted, flags: outputFlags)
                        TouchSimulator.postGestureScroll(dx: 0, dy: 0, phase: .undefined, momentumPhase: .end,
                                                         inverted: outputInverted, flags: outputFlags)
                    }
                }
            case .zoom:
                TouchSimulator.postMagnification(0, phase: .ended)
            case .rotate:
                TouchSimulator.postRotation(0, phase: .ended)
            case .spaces:
                TouchSimulator.postDockSwipe(delta: 0, type: .horizontal, phase: .ended, inverted: natural)
            case .pinch:
                TouchSimulator.postDockSwipe(delta: 0, type: .pinch, phase: .ended, inverted: natural)
            }
        }
        output = nil
        began = false
        inMomentumTail = false
        tailBegan = false
        remaining = .zero
    }

    func stop() {
        finishSession()
        momentum.stop()
    }
}
