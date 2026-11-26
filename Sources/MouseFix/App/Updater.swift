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
        // Developer switch to test against another repository: MOUSEFIX_UPDATE_REPO=owner/name
        let repo = ProcessInfo.processInfo.environment["MOUSEFIX_UPDATE_REPO"] ?? AppInfo.githubRepo
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=20")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("\(AppInfo.name)-UpdateCheck", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        NSLog("MouseFix update check: querying %@", repo)
        URLSession.shared.dataTask(with: request) { data, response, error in
            guard let data else {
                NSLog("MouseFix update check failed: %@", error?.localizedDescription ?? "no data")
                return
            }
            let releases: [Release]
            do {
                releases = try JSONDecoder().decode([Release].self, from: data)
            } catch {
                NSLog("MouseFix update check: unexpected response (%d): %@", (response as? HTTPURLResponse)?.statusCode ?? 0, "\(error)")
                return
            }
            let candidates = releases.filter { !$0.draft && (includePrereleases || !$0.prerelease) }
            guard let newest = candidates.max(by: { compare($0.tag_name, $1.tag_name) < 0 }),
                  compare(newest.tag_name, AppInfo.version) > 0 else {
                NSLog("MouseFix update check: up to date (%d releases)", releases.count)
                return
            }
            NSLog("MouseFix update check: %@ is available", newest.tag_name)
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

    /// Compares version strings like "v1.2.10" or "1.3.0-beta.2" numerically. Returns <0, 0, >0.
    /// A pre-release ("1.3.0-beta.2") is older than the final release with the same number ("1.3.0").
    static func compare(_ a: String, _ b: String) -> Int {
        func split(_ s: String) -> (core: [Int], pre: [Int]?) {
            let trimmed = s.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            let pieces = trimmed.split(separator: "-", maxSplits: 1).map(String.init)
            func numbers(_ t: String) -> [Int] { t.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) } }
            return (numbers(pieces.first ?? ""), pieces.count > 1 ? numbers(pieces[1]) : nil)
        }
        func compareNumbers(_ x: [Int], _ y: [Int]) -> Int {
            for i in 0..<max(x.count, y.count) {
                let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
                if p != q { return p < q ? -1 : 1 }
            }
            return 0
        }
        let va = split(a), vb = split(b)
        let core = compareNumbers(va.core, vb.core)
        if core != 0 { return core }
        switch (va.pre, vb.pre) {
        case (nil, nil): return 0
        case (nil, _): return 1      // final release is newer than a pre-release
        case (_, nil): return -1
        case let (x?, y?): return compareNumbers(x, y)
        }
    }
}
