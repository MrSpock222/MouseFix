import AppKit
import SwiftUI

/// Small notification that drops in at the top of the settings window
/// (e.g. "Button 5 is now captured by MouseFix") – like the toasts in Mac Mouse Fix.
final class ToastController {
    static let shared = ToastController()

    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private var clickMonitor: Any?

    func show(in window: NSWindow?, title: String, hint: String?, link: (title: String, url: URL)?) {
        guard let window, window.isVisible else { return }
        close(animated: false)

        let view = ToastView(title: title, hint: hint, link: link)
        let hosting = NSHostingView(rootView: view)
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize

        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.contentView = hosting
        panel.alphaValue = 0

        // Centered horizontally, overlapping the toolbar like in the original
        let frame = window.frame
        let origin = NSPoint(x: frame.midX - size.width / 2, y: frame.maxY - 38 - size.height)
        panel.setFrameOrigin(origin)
        window.addChildWindow(panel, ordered: .above)
        self.panel = panel

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 1
        }

        let work = DispatchWorkItem { [weak self] in self?.close(animated: true) }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)

        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { [weak self] event in
            if event.window !== self?.panel { self?.close(animated: true) }
            return event
        }
    }

    func close(animated: Bool) {
        hideWork?.cancel()
        hideWork = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        guard let panel else { return }
        self.panel = nil
        let finish = {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
        if animated {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                panel.animator().alphaValue = 0
            }, completionHandler: finish)
        } else {
            finish()
        }
    }
}

private struct ToastView: View {
    let title: String
    let hint: String?
    let link: (title: String, url: URL)?

    var body: some View {
        VStack(spacing: 6) {
            Text(markdown(title))
                .font(.system(size: 13))
            if let hint, !hint.isEmpty {
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            if let link {
                Link(link.title, destination: link.url)
                    .font(.system(size: 11))
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .frame(minWidth: 280)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.12)))
        .padding(1)
    }

    private func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

/// Builds the "Button X is now captured" messages.
enum CaptureToasts {
    static func show(old: Config, new: Config, in window: NSWindow?) {
        let added = new.capturedButtons.subtracting(old.capturedButtons).sorted()
        let removed = old.capturedButtons.subtracting(new.capturedButtons).sorted()
        let link = (title: L("Learn More"), url: AppInfo.capturedButtonsHelpURL)

        if !added.isEmpty {
            let names = list(added)
            let title = String(format: added.count == 1 ? LA("%@ is now captured by {app}") : LA("%@ are now captured by {app}"), names)
            let hint = added.count == 1 ? L("Other apps can't see the button anymore") : L("Other apps can't see these buttons anymore")
            ToastController.shared.show(in: window, title: title, hint: hint, link: link)
        } else if !removed.isEmpty {
            let names = list(removed)
            let title = String(format: removed.count == 1 ? LA("%@ is no longer captured by {app}") : LA("%@ are no longer captured by {app}"), names)
            ToastController.shared.show(in: window, title: title, hint: nil, link: link)
        } else if old.scrollingCaptured != new.scrollingCaptured {
            let title = new.scrollingCaptured ? LA("**Scrolling** is now captured by {app}") : LA("**Scrolling** is no longer captured by {app}")
            ToastController.shared.show(in: window, title: title, hint: nil, link: link)
        }
    }

    private static func list(_ buttons: [Int]) -> String {
        let names = buttons.map { "**\(TriggerText.buttonName($0))**" }
        return ListFormatter.localizedString(byJoining: names)
    }
}
