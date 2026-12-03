import OatsCore
import SwiftUI

enum PreferencePage: String, CaseIterable {
    case general = "General", ai = "AI", connections = "Connections", advanced = "Advanced"

    var icon: String {
        switch self {
        case .general: "slider.horizontal.3"
        case .ai: "sparkles"
        case .connections: "link"
        case .advanced: "gearshape.2"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @Binding var page: PreferencePage

    @Namespace private var tabs
    var body: some View {
        VStack(alignment:.leading, spacing:0) {
            Text("Settings").font(Theme.title).padding(.horizontal,32).padding(.top,32).padding(.bottom,14)
            HStack(spacing:18) {
                ForEach(PreferencePage.allCases,id:\.self) { item in
                    Button { withAnimation(Theme.navigationSpring) { page = item } } label: {
                        Text(item.rawValue).padding(.vertical,10)
                            .overlay(alignment:.bottom) { if page == item { if Theme.reduceMotion { Rectangle().fill(Theme.accent).frame(height:2) } else { Rectangle().fill(Theme.accent).frame(height:2).matchedGeometryEffect(id:"tab",in:tabs) } } }
                    }.buttonStyle(.plain).foregroundStyle(page == item ? Theme.ink : Theme.ink3)
                }
            }.padding(.horizontal,32)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    switch page {
                    case .general: GeneralTab(model: model)
                    case .ai: AITab(model: model)
                    case .connections: WorkspaceConnections()
                    case .advanced: AdvancedTab(model: model)
                    }
                }.frame(maxWidth:640, alignment: .leading).padding(32).frame(maxWidth:.infinity,alignment:.leading)
            }.id(page).transition(Theme.pageTransition).background(Theme.canvas)
        }
        .foregroundStyle(Theme.ink).tint(Theme.accent)
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).background(Theme.canvas)
        .accessibilityIdentifier("settings.tabView")
    }
}

private struct PreferenceGroup<Content: View, Header: View, Footer: View>: View {
    @ViewBuilder let content: () -> Content
    @ViewBuilder let header: () -> Header
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header().font(Theme.uiStrong).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14).background(Theme.sidebar, in: RoundedRectangle(cornerRadius: 8))
            footer().font(Theme.meta).foregroundStyle(Theme.ink2)
        }
    }
}

private extension PreferenceGroup where Header == Text, Footer == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(content: content, header: { Text(title) }, footer: { EmptyView() })
    }
}

struct GeneralTab: View {
    @ObservedObject var model: SettingsModel

    @AppStorage("appearance.sync") private var syncAppearance = true
    @AppStorage("appearance.dark") private var darkAppearance = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            LabeledContent("Appearance") {
                HStack(spacing: 4) {
                    ForEach(["Light", "Dark", "System"], id: \.self) { mode in
                        let selected = mode == (syncAppearance ? "System" : darkAppearance ? "Dark" : "Light")
                        Button {
                            if mode != "System" { darkAppearance = mode == "Dark" }
                            syncAppearance = mode == "System"
                        } label: {
                            Label(mode, systemImage: mode == "Light" ? "sun.max" : mode == "Dark" ? "moon" : "desktopcomputer")
                                .padding(.horizontal,10).padding(.vertical, 6)
                                .foregroundStyle(selected ? Theme.ink : Theme.ink2)
                                .background(selected ? Theme.accent.opacity(0.18) : .clear,
                                            in: RoundedRectangle(cornerRadius: Theme.r1))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .onChange(of: syncAppearance) { AppAppearance.apply() }
            .onChange(of: darkAppearance) { AppAppearance.apply() }
            LabeledContent("Notes folder") {
                HStack {
                    Text(model.settings.notesFolder.lastPathComponent).lineLimit(1).help(model.settings.notesFolder.path(percentEncoded:false))
                    Button("Choose…", action: model.chooseNotesFolder)
                }
            }
            Picker("Language", selection: model.language) {
                Text("System (\(SettingsModel.languageName(OatsCore.Settings().meetingLanguage)))").tag("")
                ForEach(model.languages, id: \.self) { Text(SettingsModel.languageName($0)).tag($0) }
            }
            LabeledContent("Hotkey") {
                HStack {
                    Text(model.recordingHotkey ? "Press a shortcut…" : model.hotkey?.label ?? "Off").foregroundStyle(.secondary)
                    Button(model.recordingHotkey ? "Cancel" : "Change…") {
                        model.recordingHotkey ? model.endHotkeyRecording() : model.recordHotkey()
                    }
                    if model.hotkey != nil, !model.recordingHotkey { Button("Turn Off") { model.hotkey = nil } }
                }
            }
            PreferenceGroup {
                Toggle("Ask to record when a call starts", isOn: $model.settings.askToRecordCalls)
                    .accessibilityIdentifier("settings.askToRecordCalls")
                ForEach(model.settings.ignoredCallApps, id: \.self) { id in
                    LabeledContent("Not asking for \(CallApp.named(id)?.name ?? id)") {
                        Button("Ask Again") { model.settings.ignoredCallApps.removeAll { $0 == id } }
                    }
                }
            } header: { Text("Meeting detection") } footer: {
                Text("Asks when Zoom, Teams, FaceTime, Slack, a browser tab or another call app uses your microphone along with your speakers or camera. "
                    + "A recording started from the prompt stops when the call ends.")
                    .foregroundStyle(.secondary)
            }
            PreferenceGroup {
                Toggle("Name Meetings after calendar events", isOn: model.calendarTitles)
                    .accessibilityIdentifier("settings.titleFromCalendar")
                if model.calendarDenied {
                    LabeledContent("OpenOats isn't allowed to read your calendar.") {
                        Button("Open System Settings") { NSWorkspace.shared.open(CalendarTitles.privacySettings) }
                    }
                }
            } header: { Text("Calendar") } footer: {
                Text("Optional. After a recording, OpenOats titles the Meeting after the event you were in, one with other people "
                    + "or a call link. Your calendar is read on this Mac and isn't sent anywhere.")
                    .foregroundStyle(.secondary)
            }
            PreferenceGroup {
                TextEditor(text: $model.vocabulary).font(.body).frame(height: 110)
            } header: { Text("Vocabulary") } footer: {
                Text("Names and terms, one per line. They fix misheard words in the Transcript when a Notes backend is set.")
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: model.refreshCalendarAccess)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refreshCalendarAccess() }
    }
}

struct AITab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            BackendSection(
                title: "Notes backend", offName: "None", presets: Preset<NotesBackendType>.all,
                footer: "None: the Meeting file has the Transcript only. A cloud Preset sends the Transcript to its server.",
                choice: model.choice(\.notes, presets: Preset<NotesBackendType>.all, off: .none, custom: .openAICompatible),
                config: $model.settings.notes, key: model.apiKey(\.notes), status: model.notesTest, test: model.testNotes
            )
            .accessibilityIdentifier("settings.notesBackend")
            BackendSection(
                title: "Transcription backend", offName: "On-device", presets: Preset<TranscriptionBackendType>.all,
                footer: "On-device: audio never leaves this Mac. A cloud Preset uploads the audio to its server.",
                choice: model.choice(\.transcription, presets: Preset<TranscriptionBackendType>.all, off: .onDevice, custom: .openAIStyle),
                config: $model.settings.transcription, key: model.apiKey(\.transcription), status: model.transcriptionTest,
                test: model.testTranscription
            )
            .accessibilityIdentifier("settings.transcriptionBackend")
        }
    }
}

/// One backend slot: off, a Preset (address and model prefilled as placeholders), or a custom server.
struct BackendSection<Kind: Codable & Sendable & Hashable>: View {
    let title: String, offName: String, presets: [Preset<Kind>], footer: String
    @Binding var choice: String
    @Binding var config: BackendConfig<Kind>
    @Binding var key: String
    let status: String?
    let test: () -> Void

    var body: some View {
        PreferenceGroup {
            Picker("Backend", selection: $choice) {
                Text(offName).tag("")
                ForEach(presets, id: \.name) { Text($0.name).tag($0.name) }
                Text("Custom server").tag("custom")
            }
            if !choice.isEmpty {
                let preset = presets.first { $0.name == choice }
                TextField("Address", text: $config.address.orEmpty, prompt: Text(preset?.address ?? "http://localhost:8000/v1"))
                TextField("Model", text: $config.model.orEmpty, prompt: Text(preset?.model ?? "Server default"))
                if preset?.needsKey ?? true { KeyField(key: $key) }
                HStack {
                    Button("Test", action: test)
                    if let status { Text(status).foregroundStyle(.secondary).lineLimit(2) }
                }
            }
        } header: { Text(title) } footer: { Text(footer).foregroundStyle(.secondary) }
    }
}

/// The API key, saved on Return, on leaving the field or after a pause in typing, not per keystroke.
struct KeyField: View {
    @Binding var key: String
    @State private var draft: String?
    @FocusState private var focused: Bool

    var body: some View {
        SecureField("API key", text: Binding { draft ?? key } set: { draft = $0 })
            .focused($focused)
            .onSubmit(save)
            .onChange(of: focused) { if !focused { save() } }
            .task(id: draft) {
                guard draft != nil, (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
                save()
            }
            .onDisappear(perform: save)
    }

    private func save() {
        if let draft, draft != key { key = draft }
        draft = nil
    }
}

struct AdvancedTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PreferenceGroup("Notes prompt") {
                TextEditor(text: model.notesPrompt).font(.body.monospaced()).frame(minHeight: 240)
                Button("Reset to Default") { model.settings.notesPrompt = nil }.disabled(model.settings.notesPrompt == nil)
            }
            Toggle("Delete audio after Processing", isOn: $model.settings.deleteAudioAfterProcessing)
        }
    }
}
