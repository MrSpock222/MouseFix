import Foundation
import Combine

/// Single source of truth for the user's settings. Lives on the main thread.
/// Every change is persisted (debounced) and pushed to the event-processing engine.
final class ConfigStore: ObservableObject {
    static let shared = ConfigStore()

    @Published var config: Config {
        didSet {
            guard config != oldValue else { return }
            scheduleSave()
            onChange?(config)
        }
    }

    /// Called on every change (used by the app delegate to forward the config to the engine / status item).
    var onChange: ((Config) -> Void)?

    private var saveWorkItem: DispatchWorkItem?

    static var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent(AppInfo.bundleIdentifier, isDirectory: true)
    }
    static var fileURL: URL { directoryURL.appendingPathComponent("config.json") }

    private init() {
        if let data = try? Data(contentsOf: ConfigStore.fileURL),
           let decoded = try? JSONDecoder().decode(Config.self, from: data) {
            config = decoded
        } else {
            config = Config()
        }
        if !config.remapsInitialized {
            let buttons = MouseDevices.primaryMouse()?.buttonCount ?? 3
            config.remaps = buttons >= 5 ? DefaultRemaps.fiveButtons() : DefaultRemaps.threeButtons()
            config.remapsInitialized = true
            saveNow()
        }
    }

    // MARK: Persistence

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }

    func saveNow() {
        var toSave = config
        toSave.remaps = config.activeRemaps
        do {
            try FileManager.default.createDirectory(at: ConfigStore.directoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(toSave).write(to: ConfigStore.fileURL, options: .atomic)
        } catch {
            NSLog("MouseFix: failed to save config: \(error)")
        }
    }

    // MARK: Convenience mutations

    func restoreDefaultRemaps(fiveButtons: Bool) {
        config.remaps = fiveButtons ? DefaultRemaps.fiveButtons() : DefaultRemaps.threeButtons()
    }

    func restoreDefaultScrollSettings() {
        config.scroll = ScrollConfig()
    }
}
