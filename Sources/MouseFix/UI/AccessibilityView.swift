import SwiftUI

/// Shown as a sheet over the main window until the app has Accessibility access.
struct AccessibilityView: View {
    @ObservedObject var appState = AppState.shared

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "hand.raised.square.on.square.fill")
                .font(.system(size: 44))
                .foregroundStyle(Color.accentColor)

            Text(LA("{app} needs Accessibility Access"))
                .font(.system(size: 17, weight: .semibold))

            Text(LA("To change how your mouse works, {app} needs to be able to see and modify your mouse input. Turn on {app} under Privacy & Security > Accessibility."))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button(L("Open Privacy & Security Settings")) {
                appState.requestAccessibility()
            }
            .keyboardShortcut(.defaultAction)
            .controlSize(.large)

            HintText(L("If the app is already listed but doesn't work (e.g. after an update), remove it with the '–' button and add it again."))
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(width: 440)
    }
}
