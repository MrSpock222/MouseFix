import Foundation
import CoreGraphics
import CMouseFixPrivate

/// IOHIDEventPhaseBits
enum HIDPhase: Int64 {
    case undefined = 0
    case began = 1
    case changed = 2
    case ended = 4
    case cancelled = 8
    case mayBegin = 128
}

/// CGMomentumScrollPhase
enum MomentumPhase: Int64 {
    case none = 0
    case begin = 1
    case `continue` = 2
    case end = 3
}

enum DockSwipeType: Int64 {
    case horizontal = 1
    case vertical = 2
    case pinch = 3
}

/// Undocumented CGEvent field numbers (reverse engineered by the Mac Mouse Fix project / Calftrail TouchSynthesis).
private enum Field {
    static let type: UInt32 = 55
    static let scrollDeltaAxis1: UInt32 = 11
    static let scrollDeltaAxis2: UInt32 = 12
    static let scrollIsContinuous: UInt32 = 88
    static let scrollFixedPtDeltaAxis1: UInt32 = 93
    static let scrollFixedPtDeltaAxis2: UInt32 = 94
    static let scrollPointDeltaAxis1: UInt32 = 96
    static let scrollPointDeltaAxis2: UInt32 = 97
    static let scrollPhase: UInt32 = 99
    static let scrollMomentumPhase: UInt32 = 123
    static let scrollInvertedFromDevice: UInt32 = 137

    static let gestureSubtype: UInt32 = 110
    static let gestureMagnification: UInt32 = 113
    static let gestureRotation: UInt32 = 114
    static let gestureSwipeDirection: UInt32 = 115
    static let gestureScrollX: UInt32 = 116
    static let gestureScrollY: UInt32 = 119
    static let gesturePhase: UInt32 = 132
}

private enum HIDEventType {
    static let rotation: Int64 = 5
    static let scroll: Int64 = 6
    static let zoom: Int64 = 8
    static let velocity: UInt32 = 9
    static let navigationSwipe: Int64 = 16
    static let zoomToggle: Int64 = 22
    static let dockSwipe: UInt32 = 23
}

/// Posts synthetic trackpad gestures. All methods must be called on the engine thread.
enum TouchSimulator {

    // MARK: - Simple gestures

    static func postSmartZoom() {
        guard let e = CGEvent(source: nil) else { return }
        MFCGEventSetInt(e, Field.type, 29)
        MFCGEventSetInt(e, Field.gestureSubtype, HIDEventType.zoomToggle)
        EventOutput.post(e)
    }

    /// Navigation swipe (like a 3-finger swipe left/right in Safari) – used for Back / Forward.
    static func postNavigationSwipe(left: Bool) {
        guard let e = CGEvent(source: nil) else { return }
        let swipeLeft: Int64 = 1 << 2, swipeRight: Int64 = 1 << 3
        MFCGEventSetInt(e, Field.type, 29)
        MFCGEventSetInt(e, Field.gestureSubtype, HIDEventType.navigationSwipe)
        MFCGEventSetInt(e, Field.gesturePhase, HIDPhase.began.rawValue)
        MFCGEventSetInt(e, Field.gestureSwipeDirection, left ? swipeLeft : swipeRight)
        EventOutput.post(e)
        MFCGEventSetInt(e, Field.gestureSwipeDirection, 0)
        MFCGEventSetInt(e, Field.gesturePhase, HIDPhase.ended.rawValue)
        EventOutput.post(e)
    }

    static func postMagnification(_ magnification: Double, phase: HIDPhase) {
        guard let e = CGEvent(source: nil) else { return }
        MFCGEventSetInt(e, Field.type, 29)
        MFCGEventSetInt(e, Field.gestureSubtype, HIDEventType.zoom)
        MFCGEventSetInt(e, Field.gesturePhase, phase.rawValue)
        MFCGEventSetDouble(e, Field.gestureMagnification, magnification)
        EventOutput.post(e)
    }

    static func postRotation(_ degrees: Double, phase: HIDPhase) {
        guard let e = CGEvent(source: nil) else { return }
        MFCGEventSetInt(e, Field.type, 29)
        MFCGEventSetInt(e, Field.gestureSubtype, HIDEventType.rotation)
        MFCGEventSetDouble(e, Field.gestureRotation, degrees)
        MFCGEventSetInt(e, Field.gesturePhase, phase.rawValue)
        EventOutput.post(e)
    }

    // MARK: - Gesture scroll (2-finger trackpad scroll)

    private static var pointRemainder = CGVector.zero
    private static var lineRemainder = CGVector.zero

    /// Posts a scroll event that looks like it comes from an Apple trackpad. Deltas are in pixels.
    /// - `phase` / `momentumPhase`: at least one of them must be undefined / none.
    /// - `withGesture`: also post the accompanying type-29 gesture event (needed for swipe navigation in Safari etc.).
    static func postGestureScroll(dx: Double, dy: Double, phase: HIDPhase, momentumPhase: MomentumPhase,
                                  inverted: Bool, withGesture: Bool = true, flags: CGEventFlags? = nil) {
        if phase == .began || phase == .mayBegin || momentumPhase == .begin {
            pointRemainder = .zero
            lineRemainder = .zero
        }

        // Sub-pixelate point deltas (they must be integers)
        let px = dx + pointRemainder.dx, py = dy + pointRemainder.dy
        let pointX = px.rounded(.towardZero), pointY = py.rounded(.towardZero)
        pointRemainder = CGVector(dx: px - pointX, dy: py - pointY)

        // Line deltas: pixels / 10, sub-pixelated
        let lx = pointX / 10 + lineRemainder.dx, ly = pointY / 10 + lineRemainder.dy
        let lineX = lx.rounded(.towardZero), lineY = ly.rounded(.towardZero)
        lineRemainder = CGVector(dx: lx - lineX, dy: ly - lineY)

        let isGesturePhase = phase != .undefined
        let isPhaseless = phase == .undefined && momentumPhase == .none
        // Don't spam empty events in the middle of a scroll (the sub-pixel remainder carries over)
        if pointX == 0 && pointY == 0 && (isPhaseless || phase == .changed || momentumPhase == .continue) { return }

        guard let e22 = CGEvent(source: nil) else { return }
        MFCGEventSetInt(e22, Field.type, 22)
        MFCGEventSetInt(e22, Field.scrollIsContinuous, 1)
        MFCGEventSetInt(e22, Field.scrollInvertedFromDevice, inverted ? 1 : 0)

        MFCGEventSetInt(e22, Field.scrollDeltaAxis1, Int64(lineY))
        MFCGEventSetInt(e22, Field.scrollPointDeltaAxis1, Int64(pointY))
        MFCGEventSetDouble(e22, Field.scrollFixedPtDeltaAxis1, lineY)
        MFCGEventSetInt(e22, Field.scrollDeltaAxis2, Int64(lineX))
        MFCGEventSetInt(e22, Field.scrollPointDeltaAxis2, Int64(pointX))
        MFCGEventSetDouble(e22, Field.scrollFixedPtDeltaAxis2, lineX)

        MFCGEventSetInt(e22, Field.scrollPhase, phase.rawValue)
        MFCGEventSetInt(e22, Field.scrollMomentumPhase, momentumPhase.rawValue)
        e22.location = CGEvent(source: nil)?.location ?? .zero
        if let flags { e22.flags = flags }

        EventOutput.post(e22)

        if isGesturePhase && withGesture {
            guard let e29 = CGEvent(source: nil) else { return }
            MFCGEventSetInt(e29, Field.type, 29)
            MFCGEventSetInt(e29, Field.gestureSubtype, HIDEventType.scroll)
            let gx = dx * 1.67, gy = dy * 1.67
            MFCGEventSetDouble(e29, Field.gestureScrollX, gx == 0 ? -0.0 : gx)
            MFCGEventSetDouble(e29, Field.gestureScrollY, gy == 0 ? -0.0 : gy)
            MFCGEventSetInt(e29, Field.gesturePhase, phase.rawValue)
            EventOutput.post(e29)
        }
    }

    // MARK: - Dock swipe (3/4-finger gestures: Spaces, Mission Control, App Exposé, Launchpad, Desktop)

    private static var dockOriginOffset: Double = 0
    private static var dockLastDelta: Double = 0
    private static var dockResendGeneration = 0

    private static let isMacOS27OrLater = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0))
    private static let isMacOS26OrLater = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0))

    /// - Parameters:
    ///   - delta: progress delta. ±1.0 roughly corresponds to a full transition.
    ///   - inverted: whether natural scrolling is on (content follows fingers).
    static func postDockSwipe(delta inputDelta: Double, type: DockSwipeType, phase inputPhase: HIDPhase, inverted inputInverted: Bool) {
        var d = inputDelta
        var inverted = inputInverted
        var phase = inputPhase

        if !isMacOS26OrLater && type == .pinch && !inverted {
            // Work around an Apple bug where the exit speed is interpreted in the wrong direction (from MMF)
            inverted = true
            d = -d
        }

        switch phase {
        case .began:
            dockOriginOffset = d
        case .changed:
            if d == 0 { return }
            dockOriginOffset += d
        default:
            break
        }

        var exitSpeed: Double = 0
        if phase == .ended || phase == .cancelled {
            exitSpeed = dockLastDelta * 100
        }
        if phase == .ended {
            // If the last movement went back towards the origin, cancel instead of completing
            phase = (dockLastDelta.sign == dockOriginOffset.sign) ? .ended : .cancelled
        }

        var events: [CGEvent] = []

        if isMacOS27OrLater && MFHIDEventAPIAvailable() {
            // macOS 27+: the CGEvent fields are ignored, an attached IOHIDEvent is used instead.
            var progress = dockOriginOffset
            if inverted { progress *= -1 }

            let options = UInt32(truncatingIfNeeded: phase.rawValue << 24)
            guard let hid = MFHIDEventCreate(HIDEventType.dockSwipe, 0, options) else { return }
            defer { MFHIDEventRelease(hid) }
            let base = HIDEventType.dockSwipe << 16
            MFHIDEventSetInteger(hid, base | 1, Int(type.rawValue))     // Motion
            MFHIDEventSetInteger(hid, base | 5, 3)                      // Flavor: DockPrimary
            MFHIDEventSetDouble(hid, base | 2, progress)                // Progress

            if phase == .ended || phase == .cancelled,
               let velocity = MFHIDEventCreate(HIDEventType.velocity, 0, 0) {
                let vbase = HIDEventType.velocity << 16
                MFHIDEventSetDouble(velocity, vbase | 0, exitSpeed)
                MFHIDEventSetDouble(velocity, vbase | 1, exitSpeed)
                MFHIDEventSetDouble(velocity, vbase | 2, 0)
                MFHIDEventAppend(hid, velocity)
                MFHIDEventRelease(velocity)
            }

            guard let e30 = CGEvent(source: nil) else { return }
            MFCGEventSetInt(e30, Field.type, 30) // same as CGEventSetType(e, 30)
            guard MFCGEventSetHIDEvent(e30, hid) else { return }
            events.append(e30)
        } else {
            // macOS ≤ 26: everything is encoded in CGEvent fields.
            let valFor41: Double = 33231
            guard let e29 = CGEvent(source: nil), let e30 = CGEvent(source: nil) else { return }
            MFCGEventSetDouble(e29, 55, 29)
            MFCGEventSetDouble(e29, 41, valFor41)

            MFCGEventSetDouble(e30, 55, 30)
            MFCGEventSetDouble(e30, 110, Double(HIDEventType.dockSwipe))
            MFCGEventSetDouble(e30, 132, Double(phase.rawValue))
            MFCGEventSetDouble(e30, 134, Double(phase.rawValue))
            MFCGEventSetDouble(e30, 124, dockOriginOffset)
            let f32 = Float32(dockOriginOffset)
            MFCGEventSetInt(e30, 135, Int64(f32.bitPattern))
            MFCGEventSetDouble(e30, 41, valFor41)
            let weird: Double
            switch type {
            case .horizontal: weird = 1.401298464324817e-45
            case .vertical:   weird = 2.802596928649634e-45
            case .pinch:      weird = 4.203895392974451e-45
            }
            MFCGEventSetDouble(e30, 119, weird)
            MFCGEventSetDouble(e30, 139, weird)
            MFCGEventSetDouble(e30, 123, Double(type.rawValue))
            MFCGEventSetDouble(e30, 165, Double(type.rawValue))
            MFCGEventSetInt(e30, 136, inverted ? 1 : 0)
            if phase == .ended || phase == .cancelled {
                MFCGEventSetDouble(e30, 129, exitSpeed)
                MFCGEventSetDouble(e30, 130, exitSpeed)
            }
            events.append(e30)
            events.append(e29)
        }

        for e in events { EventOutput.post(e) }

        if phase == .began {
            dockResendGeneration += 1
        } else if phase == .ended || phase == .cancelled {
            // The system sometimes drops the end event when under load ("stuck bug").
            // Re-sending it after 0.2s and 0.5s makes it reliable.
            dockResendGeneration += 1
            let generation = dockResendGeneration
            for delay in [0.2, 0.5] {
                Engine.shared.after(delay) {
                    guard generation == dockResendGeneration else { return }
                    for e in events { EventOutput.post(e) }
                }
            }
        }

        dockLastDelta = d
    }
}
