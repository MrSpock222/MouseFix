import SwiftUI

/// Separator with some breathing room, like the boxes between sections in Mac Mouse Fix.
struct SectionSeparator: View {
    var body: some View {
        Divider().padding(.vertical, 8)
    }
}

struct GeneralTab: View {
    @ObservedObject var store = ConfigStore.shared
    @ObservedObject var appState = AppState.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Enable section: title left, switch right
            HStack {
                Text(LA("Enable {app}"))
                    .font(.system(size: 14, weight: .bold))
                Spacer()
                Toggle("", isOn: $store.config.general.enabled)
                    .toggleStyle(.switch)
                    .controlSize(.large)
                    .labelsHidden()
            }
            .frame(height: 50)

            HintText(LA("{app} stays enabled after you quit the app"))
                .padding(.top, 4)

            if let message = appState.loginItemMessage {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    VStack(alignment: .leading, spacing: 4) {
                        HintText(message)
                        Button(L("Open Login Items Settings")) { appState.openLoginItemsSettings() }
                            .controlSize(.small)
                    }
                }
                .padding(.top, 10)
            }

            SectionSeparator().padding(.top, 8)

            CheckboxWithHint(title: L("Show in Menu Bar"),
                             hint: L("Lets you quickly turn off or on features like smooth scrolling"),
                             isOn: $store.config.general.showMenuBarItem)

            SectionSeparator()

            Toggle(L("Check for Updates"), isOn: $store.config.general.checkForUpdates)
                .toggleStyle(.checkbox)
                .onChange(of: store.config.general.checkForUpdates) { on in
                    if on { Updater.checkIfNeeded(force: true) }
                }

            VStack(alignment: .leading, spacing: 3) {
                Toggle(L("Get Beta Versions"), isOn: $store.config.general.checkForPrereleases)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.system(size: 11))
                    .disabled(!store.config.general.checkForUpdates)
                HintText(L("You'll be notified of updates when you open this window"))
            }
            .padding(.leading, 20)
            .padding(.top, 8)
        }
        .frame(width: 320, alignment: .leading)
        .tabContent(width: 380)
    }
}
