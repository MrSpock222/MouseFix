import AppKit
import ApplicationServices
import ServiceManagement

/// UI-facing app state that isn't part of the persisted config.
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published private(set) var accessibilityGranted = AXIsProcessTrusted()
    @Published private(set) var loginItemMessage: String?

    private var pollTimer: Timer?
    var onAccessibilityChange: ((Bool) -> Void)?

    private init() {}

    // MARK: Accessibility

    func startAccessibilityPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshAccessibility()
        }
    }

    func refreshAccessibility() {
        let trusted = AXIsProcessTrusted()
        guard trusted != accessibilityGranted else { return }
        accessibilityGranted = trusted
        onAccessibilityChange?(trusted)
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openAccessibilitySettings()
    }

    func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    func openMouseSettings() {
        if !open("x-apple.systempreferences:com.apple.Mouse-Settings.extension") {
            open("x-apple.systempreferences:com.apple.preference.mouse")
        }
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    @discardableResult
    private func open(_ string: String) -> Bool {
        guard let url = URL(string: string) else { return false }
        return NSWorkspace.shared.open(url)
    }

    // MARK: Login item

    /// "Enable" in the General tab also makes the app start at login (like the Mac Mouse Fix helper).
    func syncLoginItem(enabled: Bool) {
        let service = SMAppService.mainApp
        // Only register as login item when installed – not for development builds in some build folder
        let path = Bundle.main.bundlePath
        let installed = path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/")
        let enabled = enabled && installed
        do {
            if enabled {
                if service.status != .enabled { try service.register() }
            } else {
                if service.status == .enabled || service.status == .requiresApproval { try service.unregister() }
            }
        } catch {
            NSLog("MouseFix: login item update failed: \(error.localizedDescription)")
        }
        if enabled && service.status == .requiresApproval {
            loginItemMessage = LA("Allow {app} under System Settings > General > Login Items, so it starts automatically.")
        } else {
            loginItemMessage = nil
        }
    }
}
