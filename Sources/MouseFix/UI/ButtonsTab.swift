import SwiftUI
import AppKit

/// Coordinates the "+" field: forwards captured triggers into the remap table.
final class AddFieldModel: ObservableObject {
    static let shared = AddFieldModel()

    /// The remap whose effect menu should pop open (newly added or already existing one).
    @Published var openPopUpFor: UUID?
    /// Briefly highlighted row (when the captured trigger already existed).
    @Published var highlighted: UUID?
    @Published var hovering = false

    private init() {
        Engine.shared.onAddModeCapture = { [weak self] trigger, modifiers in
            self?.captured(trigger, modifiers)
        }
    }

    func setHovering(_ hovering: Bool) {
        guard self.hovering != hovering else { return }
        self.hovering = hovering
        Engine.shared.setAddMode(hovering)
    }

    private func captured(_ trigger: Trigger, _ modifiers: KeyboardModifiers) {
        let store = ConfigStore.shared
        if let existing = store.config.remaps.first(where: { $0.trigger == trigger && $0.modifiers == modifiers }) {
            highlighted = existing.id
            openPopUpFor = existing.id
        } else {
            let remap = Remap(trigger: trigger, modifiers: modifiers, effect: nil)
            store.config.remaps.append(remap)
            openPopUpFor = remap.id
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.highlighted = nil }
    }
}

struct ButtonsTab: View {
    @ObservedObject var store = ConfigStore.shared
    @ObservedObject var addModel = AddFieldModel.shared
    @ObservedObject var appState = AppState.shared
    @ViewState private var showOptions = false
    @ViewState private var showRestore = false
    @ViewState private var recordingFor: UUID?

    static let contentWidth: CGFloat = 541
    static let leftColumnWidth: CGFloat = 298
    private let maxTableHeight: CGFloat = 330

    /// Remaps grouped by button, each group sorted like in Mac Mouse Fix.
    private var groups: [(button: Int, remaps: [Remap])] {
        let sorted = store.config.remaps.sorted { a, b in
            if a.trigger.button != b.trigger.button { return a.trigger.button < b.trigger.button }
            if a.modifiers.rawValue != b.modifiers.rawValue { return a.modifiers.rawValue < b.modifiers.rawValue }
            if a.trigger.level != b.trigger.level { return a.trigger.level < b.trigger.level }
            return a.trigger.kind.sortOrder < b.trigger.kind.sortOrder
        }
        var result: [(Int, [Remap])] = []
        for remap in sorted {
            if let last = result.last, last.0 == remap.trigger.button {
                result[result.count - 1].1.append(remap)
            } else {
                result.append((remap.trigger.button, [remap]))
            }
        }
        return result.map { (button: $0.0, remaps: $0.1) }
    }

    var body: some View {
        VStack(spacing: 0) {
            AddField(hovering: addModel.hovering, onHover: { addModel.setHovering($0) })

            HintText(L("Move the mouse pointer inside the '+' field, then *Click* a mouse button to assign an action to it.\nYou can also *Double Click*, *Click and Drag* and more."),
                     markdown: true, boldEmphasis: true)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 18)

            if !appState.accessibilityGranted {
                warning(LA("{app} needs Accessibility access to capture your mouse buttons."))
            } else if !store.config.general.enabled {
                warning(LA("{app} is disabled. Turn it on in the General tab to use your buttons."))
            }

            if !store.config.remaps.isEmpty {
                table
            }

            HStack {
                Button(L("Options...")) { showOptions = true }
                Spacer()
                Button(L("Restore Defaults...")) { showRestore = true }
            }
            .padding(.top, 14)
        }
        .frame(width: Self.contentWidth)
        .tabContent(width: Self.contentWidth + 46, horizontalPadding: 23)
        .sheet(isPresented: $showOptions) { ButtonOptionsSheet() }
        .sheet(isPresented: $showRestore) { RestoreDefaultsSheet() }
    }

    private func warning(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            HintText(text)
        }
        .padding(.bottom, 12)
    }

    // MARK: Table

    @ViewBuilder
    private var table: some View {
        let rowCount = store.config.remaps.count + groups.count
        let content = tableRows
        Group {
            if rowCount > 9 {
                ScrollView { content }.frame(height: maxTableHeight)
            } else {
                content
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor)))
    }

    private var tableRows: some View {
        VStack(spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.element.button) { index, group in
                if index > 0 { Divider() }
                GroupHeaderRow(title: TriggerText.buttonName(group.button))
                ForEach(group.remaps) { remap in
                    Divider()
                    RemapRow(remap: remap,
                             highlighted: addModel.highlighted == remap.id,
                             autoOpen: addModel.openPopUpFor == remap.id && recordingFor == nil,
                             isRecording: recordingFor == remap.id,
                             onSelect: { setEffect($0, for: remap.id) },
                             onRecord: { recordingFor = remap.id; addModel.openPopUpFor = nil },
                             onRecorded: { effect in
                                 recordingFor = nil
                                 if let effect { setEffect(effect, for: remap.id) } else { removeIfEmpty(remap.id) }
                             },
                             onAutoOpenFinished: { selected in
                                 if addModel.openPopUpFor == remap.id { addModel.openPopUpFor = nil }
                                 if !selected && recordingFor != remap.id { removeIfEmpty(remap.id) }
                             },
                             onDelete: { delete(remap.id) })
                }
            }
        }
    }

    private func setEffect(_ effect: Effect, for id: UUID) {
        guard let i = store.config.remaps.firstIndex(where: { $0.id == id }) else { return }
        store.config.remaps[i].effect = effect
    }

    private func removeIfEmpty(_ id: UUID) {
        store.config.remaps.removeAll { $0.id == id && $0.effect == nil }
    }

    private func delete(_ id: UUID) {
        store.config.remaps.removeAll { $0.id == id }
    }
}

// MARK: - Rows

private struct ColumnSeparator: View {
    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(width: 1)
    }
}

private struct GroupHeaderRow: View {
    let title: String

    var body: some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .padding(.leading, 10)
                .frame(width: ButtonsTab.leftColumnWidth, alignment: .leading)
            ColumnSeparator()
            Spacer(minLength: 0)
        }
        .frame(height: 30)
        .background(Color.primary.opacity(0.035))
    }
}

private struct RemapRow: View {
    let remap: Remap
    let highlighted: Bool
    let autoOpen: Bool
    let isRecording: Bool
    let onSelect: (Effect) -> Void
    let onRecord: () -> Void
    let onRecorded: (Effect?) -> Void
    let onAutoOpenFinished: (Bool) -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 9) {
                Button(action: onDelete) {
                    Image(systemName: "minus")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 14, height: 12)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(L("Delete"))

                Text(TriggerText.attributed(for: remap.trigger, modifiers: remap.modifiers, includeButtonName: false))
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.leading, 10)
            .frame(width: ButtonsTab.leftColumnWidth, alignment: .leading)

            ColumnSeparator()

            Group {
                if isRecording {
                    ShortcutRecordingField(onFinish: onRecorded)
                } else {
                    EffectPopUpButton(kind: remap.trigger.kind,
                                      current: remap.effect,
                                      autoOpen: autoOpen,
                                      onSelect: onSelect,
                                      onRecordShortcut: onRecord,
                                      onAutoOpenFinished: onAutoOpenFinished,
                                      tableStyle: true)
                        .padding(.leading, 6)
                        .frame(height: 24)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.07)))
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
        }
        .frame(height: 36)
        .background(highlighted ? Color.accentColor.opacity(0.15) : Color.clear)
        .contentShape(Rectangle())
        .contextMenu {
            Button(L("Delete"), role: .destructive, action: onDelete)
        }
        .animation(.easeOut(duration: 0.2), value: highlighted)
    }
}

private struct ShortcutRecordingField: View {
    let onFinish: (Effect?) -> Void
    @StateObject private var recorder = ShortcutRecorder()

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "keyboard")
            Text(recorder.liveModifiers.isEmpty ? L("Type a Shortcut") : recorder.liveModifiers.symbols)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                recorder.stop()
                onFinish(nil)
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.borderless)
            .help(L("Cancel (Esc)"))
        }
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.accentColor.opacity(0.15)))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.accentColor))
        .onAppear {
            recorder.start(onCapture: { keyCode, flags in
                onFinish(.keyboardShortcut(keyCode: keyCode, modifiers: flags))
            }, onCancel: {
                onFinish(nil)
            })
        }
        .onDisappear { recorder.stop() }
    }
}

// MARK: - Add field

private struct AddField: View {
    let hovering: Bool
    let onHover: (Bool) -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(hovering ? 0.07 : 0.03))
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(hovering ? Color.accentColor.opacity(0.6) : Color(nsColor: .separatorColor),
                              lineWidth: hovering ? 1.5 : 1)
            Image(systemName: "plus")
                .font(.system(size: 62, weight: .light))
                .foregroundStyle(hovering ? Color.accentColor : Color.secondary.opacity(0.8))
        }
        .frame(height: 150)
        .contentShape(Rectangle())
        .onHover(perform: onHover)
        .onDisappear { onHover(false) }
        .animation(.easeInOut(duration: 0.15), value: hovering)
        .help(L("Click here with a mouse button to add it"))
    }
}

// MARK: - Sheets

private struct ButtonOptionsSheet: View {
    @ObservedObject var store = ConfigStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            CheckboxWithHint(title: L("Lock Mouse Pointer During 'Click and Drag' Gestures"),
                             hint: L("Recommended for Trackball Mice"),
                             isOn: $store.config.general.lockPointerDuringDrag)
            HStack {
                Spacer()
                Button(L("Done")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 420)
    }
}

private struct RestoreDefaultsSheet: View {
    @ObservedObject var store = ConfigStore.shared
    @Environment(\.dismiss) private var dismiss
    @ViewState private var fiveButtons: Bool
    @ViewState private var alreadyUsing = false
    private let mouse: MouseInfo?

    init() {
        let mouse = MouseDevices.primaryMouse()
        self.mouse = mouse
        _fiveButtons = ViewState(initialValue: (mouse?.buttonCount ?? 3) >= 5)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("Restore Default for ..."))
                .font(.headline)

            Picker("", selection: $fiveButtons) {
                Text(L("Mouse with 3 buttons")).tag(false)
                Text(L("Mouse with 5+ buttons")).tag(true)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            if let mouse {
                HintText(String(format: L("Your mouse (**%@**) says it has **%d** buttons"), mouse.name, mouse.buttonCount),
                         markdown: true)
            }

            if alreadyUsing {
                HintText(fiveButtons ? L("You're **already using** the default setting for mice with **5+ buttons**")
                                     : L("You're **already using** the default setting for mice with **3 buttons**"),
                         markdown: true)
            }

            HStack {
                Spacer()
                Button(L("Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L("Restore")) {
                    let defaults = fiveButtons ? DefaultRemaps.fiveButtons() : DefaultRemaps.threeButtons()
                    if DefaultRemaps.sameRemaps(store.config.activeRemaps, defaults) {
                        alreadyUsing = true
                    } else {
                        store.restoreDefaultRemaps(fiveButtons: fiveButtons)
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 400)
        .onChange(of: fiveButtons) { _ in alreadyUsing = false }
    }
}
