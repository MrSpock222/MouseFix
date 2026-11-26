import SwiftUI
import AppKit

struct AboutTab: View {
    var body: some View {
        VStack(spacing: 0) {
            // Header: icon, name, version, credits
            VStack(spacing: 4) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 58, height: 58)
                    .onTapGesture {
                        // Like in Mac Mouse Fix: ⌘⇧-click the icon to reveal the configuration file
                        let flags = NSEvent.modifierFlags
                        if flags.contains(.command) && flags.contains(.shift) {
                            NSWorkspace.shared.activateFileViewerSelecting([ConfigStore.fileURL])
                        }
                    }
                    .help(LA("Hold Command (⌘) and Shift (⇧), then click this icon to reveal {app}'s configuration file in Finder"))

                Text(AppInfo.name)
                    .font(.system(size: 13, weight: .bold))
                    .padding(.top, 4)
                Text(LF("Version %@ (%@)", AppInfo.version, AppInfo.build))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Text(LF("Created by %@", AppInfo.author))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                HStack(spacing: 3) {
                    Text(L("Based on"))
                    Link("Mac Mouse Fix", destination: AppInfo.originalProjectURL)
                    Text(L("by Noah Nuebling"))
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
            .padding(.bottom, 4)

            SectionSeparator()

            Grid(alignment: .leading, horizontalSpacing: 40, verticalSpacing: 18) {
                GridRow {
                    AboutLink(L("Submit Feedback"), "rectangle.3.group.bubble.left", AppInfo.issuesURL)
                    AboutLink(L("Check It Out on GitHub"), "arrow.triangle.branch", AppInfo.repoURL)
                }
                GridRow {
                    AboutLink(L("Get Help"), "questionmark", AppInfo.helpURL)
                    AboutLink(L("Visit the Original Website"), "safari", AppInfo.originalWebsiteURL)
                }
                Divider()
                    .gridCellColumns(2)
                GridRow {
                    AboutLink(L("Acknowledgements"), "hands.sparkles", AppInfo.originalAcknowledgementsURL)
                    AboutLink(L("Support the Original"), "heart.text.square", AppInfo.originalWebsiteURL)
                }
            }
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity)
        .tabContent(width: 460, top: 22, bottom: 22)
    }
}

private struct AboutLink: View {
    let title: String
    let symbol: String
    let url: URL

    init(_ title: String, _ symbol: String, _ url: URL) {
        self.title = title
        self.symbol = symbol
        self.url = url
    }

    var body: some View {
        Link(destination: url) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 15))
                    .frame(width: 22)
                Text(title)
                    .font(.system(size: 13))
            }
        }
        .foregroundStyle(Color.accentColor)
        .onHover { inside in
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}
