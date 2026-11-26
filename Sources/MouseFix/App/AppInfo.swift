import Foundation

enum AppInfo {
    static var name: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "MouseFix"
    }
    static var bundleIdentifier: String { Bundle.main.bundleIdentifier ?? "local.mousefix" }
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    static let author = "MrSpock222"
    static let githubRepo = "MrSpock222/MouseFix"
    static let repoURL = URL(string: "https://github.com/\(githubRepo)")!
    static let issuesURL = URL(string: "https://github.com/\(githubRepo)/issues")!
    static let helpURL = URL(string: "https://github.com/\(githubRepo)#readme")!
    static let capturedButtonsHelpURL = URL(string: "https://github.com/\(githubRepo)#abgefangene-tasten")!

    static let originalProjectURL = URL(string: "https://github.com/noah-nuebling/mac-mouse-fix")!
    static let originalWebsiteURL = URL(string: "https://macmousefix.com/")!
    static let originalAcknowledgementsURL = URL(string: "https://github.com/noah-nuebling/mac-mouse-fix/blob/master/Acknowledgements.md")!
}

/// Localization helper. The English text is the key; translations live in `Resources/<lang>.lproj/Localizable.strings`.
@inline(__always)
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Localized format string helper.
func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), arguments: args)
}

/// Replaces the placeholder "{app}" with the app's name.
func LA(_ key: String) -> String {
    L(key).replacingOccurrences(of: "{app}", with: AppInfo.name)
}
