import AppKit

/// "Check for Updates": looks at the GitHub releases of this project when the settings window opens.
enum Updater {
    private struct Release: Decodable {
        let tag_name: String
        let html_url: String
        let prerelease: Bool
        let draft: Bool
    }

    private static var lastCheck: Date?

    /// Checks at most once every few hours unless `force` is set.
    static func checkIfNeeded(force: Bool = false) {
        let general = ConfigStore.shared.config.general
        guard general.checkForUpdates || force else { return }
        if !force, let lastCheck, Date().timeIntervalSince(lastCheck) < 3 * 3600 { return }
        lastCheck = Date()

        let includePrereleases = general.checkForPrereleases
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(AppInfo.githubRepo)/releases?per_page=20")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("\(AppInfo.name)-UpdateCheck", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data, let releases = try? JSONDecoder().decode([Release].self, from: data) else { return }
            let candidates = releases.filter { !$0.draft && (includePrereleases || !$0.prerelease) }
            guard let newest = candidates.max(by: { compare($0.tag_name, $1.tag_name) < 0 }),
                  compare(newest.tag_name, AppInfo.version) > 0 else { return }
            DispatchQueue.main.async { present(newest) }
        }.resume()
    }

    private static func present(_ release: Release) {
        let version = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let alert = NSAlert()
        alert.messageText = LA("A new version of {app} is available")
        alert.informativeText = String(format: L("Version %@ is available. You're using version %@."), version, AppInfo.version)
        alert.addButton(withTitle: L("Download"))
        alert.addButton(withTitle: L("Later"))
        if alert.runModal() == .alertFirstButtonReturn, let url = URL(string: release.html_url) {
            NSWorkspace.shared.open(url)
        }
    }

    /// Compares version strings like "v1.2.10" numerically. Returns <0, 0, >0.
    static func compare(_ a: String, _ b: String) -> Int {
        func parts(_ s: String) -> [Int] {
            s.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                .split(whereSeparator: { !$0.isNumber })
                .compactMap { Int($0) }
        }
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }
}
