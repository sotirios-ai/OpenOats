import AppKit
import FoundationModels
import OatsCore
import SwiftUI

struct PrivateModel: NotesBackend {
    let name = "Apple Intelligence"
    let contextTokens = 4096
    func complete(system: String, user: String) async throws -> String {
        guard #available(macOS 26, *), SystemLanguageModel.default.isAvailable else {
            throw WorkspaceError("Enable Apple Intelligence on a compatible Mac to use on-device writing.")
        }
        try Task.checkCancellation()
        return try await LanguageModelSession(instructions: system).respond(to: user).content
    }
}

struct MeetingWriting: View {
    let entry: MeetingEntry
    let recipients: [String]
    @Environment(\.dismiss) private var dismiss
    @State private var to = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var summary = ""
    @State private var status = ""
    @State private var busy = false
    @State private var draft = true
    private var key: String { "writing." + MeetingPeople.linkKey(entry) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text(entry.title).font(Theme.heading); Spacer(); Button("Done") { dismiss() } }
            Picker("Writing", selection: $draft) {
                Text("Follow-up email").tag(true)
                Text("Private summary").tag(false)
            }.pickerStyle(.segmented)
            if draft {
                TextField("Recipients, separated by commas", text: $to)
                TextField("Subject", text: $subject)
            }
            TextEditor(text: draft ? $bodyText : $summary).font(Theme.ui)
            HStack {
                Button(draft ? "Draft on this Mac" : "Summarize on this Mac") { generate() }
                    .disabled(busy)
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                if draft {
                    Button("Open in Apple Mail") { compose() }.disabled(bodyText.isEmpty || busy)
                }
            }
            if !status.isEmpty { Text(status).font(Theme.meta).foregroundStyle(Theme.ink2) }
        }.padding(20).frame(width: 600, height: 440).background(Theme.canvas)
        .onAppear {
            let saved = UserDefaults.standard.dictionary(forKey: key) as? [String:String] ?? [:]
            to = saved["to"] ?? recipients.joined(separator: ", ")
            subject = saved["subject"] ?? "Follow-up · " + entry.title
            bodyText = saved["body"] ?? ""
            summary = saved["summary"] ?? ""
        }
        .onChange(of: [to, subject, bodyText, summary]) { save() }
    }
    private func save() {
        UserDefaults.standard.set(["to":to, "subject":subject, "body":bodyText, "summary":summary], forKey:key)
    }
    private func generate() {
        let writingEmail = draft
        let previous = writingEmail ? bodyText : summary
        busy = true; status = ""
        Task {
            defer { busy = false }
            do {
                guard let file = entry.meetingFile else { throw WorkspaceError("Meeting file unavailable.") }
                let text = try String(contentsOf: file, encoding: .utf8)
                let notes = try await NotesWriter.write(text, transcript:true, system:NotesWriter.defaultPrompt, PrivateModel())
                if writingEmail {
                    let result = try await PrivateModel().complete(system:"Write only a concise follow-up email body based on these notes. Include agreed next steps. Never invent commitments.", user:notes)
                    guard bodyText == previous else { throw WorkspaceError("Your edits were preserved. Generate again when ready.") }
                    bodyText = result
                } else {
                    guard summary == previous else { throw WorkspaceError("Your edits were preserved. Generate again when ready.") }
                    summary = notes
                }
                save()
            } catch { status = error.localizedDescription }
        }
    }
    private func compose() {
        let emails = to.split(separator:",").map { $0.trimmingCharacters(in:.whitespaces) }
        guard emails.allSatisfy({ $0.wholeMatch(of: /[A-Za-z0-9._%+'-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/) != nil }),
              subject.rangeOfCharacter(from:.newlines) == nil else { status = "Check the recipients and subject."; return }
        func encode(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? "" }
        guard let url = URL(string:"mailto:" + emails.map(encode).joined(separator:",") + "?subject=" + encode(subject) + "&body=" + encode(bodyText)),
              let mail = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.mail") else { status = "Apple Mail is unavailable."; return }
        NSWorkspace.shared.open([url], withApplicationAt:mail, configuration:.init()) { _, error in
            if let error { Task { @MainActor in status = error.localizedDescription } }
        }
    }
}
