import SwiftUI

struct ScrollingTab: View {
    @ObservedObject var store = ConfigStore.shared

    private var scroll: Binding<ScrollConfig> { $store.config.scroll }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Smoothness
            HStack(spacing: 6) {
                Text(L("Smoothness:"))
                Picker("", selection: scroll.smoothness) {
                    Text(L("Off")).tag(Smoothness.off)
                    Text(L("Regular")).tag(Smoothness.regular)
                    Text(L("High")).tag(Smoothness.high)
                }
                .labelsHidden()
                .fixedSize()
            }

            if store.config.scroll.smoothness == .high {
                CheckboxWithHint(title: L("Trackpad Simulation"),
                                 hint: L("Move between pages in Safari by scrolling horizontally, and more"),
                                 isOn: scroll.trackpadSimulation)
                    .padding(.top, 10)
            }

            Toggle(L("Reverse Direction"), isOn: scroll.reverseDirection)
                .toggleStyle(.checkbox)
                .padding(.top, 10)

            SectionSeparator()

            // Speed
            HStack(spacing: 6) {
                Text(L("Speed:"))
                Picker("", selection: scroll.speed) {
                    Text(L("macOS")).tag(ScrollSpeed.system)
                    Divider()
                    Text(L("Low")).tag(ScrollSpeed.low)
                    Text(L("Medium")).tag(ScrollSpeed.medium)
                    Text(L("High")).tag(ScrollSpeed.high)
                }
                .labelsHidden()
                .fixedSize()
            }

            Group {
                if store.config.scroll.speed == .system {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        HintText(L("Set speed under System Settings > Mouse > Scrolling Speed"))
                        Button {
                            AppState.shared.openMouseSettings()
                        } label: {
                            Image(systemName: "arrow.up.forward.app").font(.system(size: 11))
                        }
                        .buttonStyle(.borderless)
                        .help(L("Open Mouse Settings"))
                    }
                    .padding(.leading, 18)
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        Toggle(L("Precision"), isOn: scroll.preciseScrolling)
                            .toggleStyle(.checkbox)
                        HintText(L("Scroll precisely, even without a keyboard modifier, by moving the scroll wheel *slowly*"),
                                 boldEmphasis: true)
                            .padding(.leading, 20)
                    }
                }
            }
            .padding(.top, 10)

            SectionSeparator()

            // Keyboard modifiers
            HStack(alignment: .top) {
                Text(L("Keyboard Modifiers:"))
                Spacer()
                Button {
                    var s = store.config.scroll
                    let d = ScrollConfig()
                    s.preciseModifier = d.preciseModifier
                    s.horizontalModifier = d.horizontalModifier
                    s.zoomModifier = d.zoomModifier
                    s.swiftModifier = d.swiftModifier
                    store.config.scroll = s
                } label: {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help(L("Restore Default Modifiers"))
            }

            Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 10) {
                GridRow {
                    modifierCell(L("Scroll Horizontally"), \.horizontalModifier)
                    modifierCell(L("Zoom In or Out"), \.zoomModifier)
                }
                GridRow {
                    modifierCell(L("Scroll Swiftly"), \.swiftModifier)
                    modifierCell(L("Scroll Precisely"), \.preciseModifier)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
        }
        .frame(width: 350, alignment: .leading)
        .animation(.easeInOut(duration: 0.15), value: store.config.scroll)
        .tabContent(width: 410)
    }

    private func modifierCell(_ title: String, _ keyPath: WritableKeyPath<ScrollConfig, KeyboardModifiers>) -> some View {
        HStack(spacing: 7) {
            ModifierCaptureField(value: Binding(
                get: { store.config.scroll[keyPath: keyPath] },
                set: { newValue in
                    // A modifier combination can only be used for one modification
                    var s = store.config.scroll
                    if !newValue.isEmpty {
                        for other in [\ScrollConfig.preciseModifier, \.horizontalModifier, \.zoomModifier, \.swiftModifier]
                        where other != keyPath && s[keyPath: other] == newValue {
                            s[keyPath: other] = []
                        }
                    }
                    s[keyPath: keyPath] = newValue
                    store.config.scroll = s
                }))
            Text(title)
                .font(.system(size: 12))
        }
    }
}
