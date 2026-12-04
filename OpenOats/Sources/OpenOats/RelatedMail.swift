import EventKit
import OatsCore
import SwiftUI

struct LinkedEvent: Identifiable {
    let id: String
    let title: String
    let calendarColor: Color
    let calendarName: String
    let startDate: Date
    let endDate: Date
    let joinURL: URL?
    let names: [String: String]
    let hasGuests: Bool
    let addresses: Set<String>

    init?(_ event: EKEvent) {
        guard let start = event.startDate, let end = event.endDate,
              CalendarEvent(event) != nil else { return nil }
        joinURL = CalendarTitles.joinURL(for:event)
        startDate = start
        endDate = end
        id = event.calendarItemIdentifier + "/" + String((event.occurrenceDate ?? start).timeIntervalSince1970)
        title = event.title ?? "Untitled"
        calendarColor = event.calendar?.cgColor.map { Color(cgColor:$0) } ?? Theme.accent
        calendarName = event.calendar?.title ?? "Calendar"
        var people = event.attendees ?? []
        hasGuests = people.contains { !$0.isCurrentUser }
        if let organizer = event.organizer { people.append(organizer) }
        var emails = Set<String>()
        var displayNames = [String: String]()
        for person in people where !person.isCurrentUser {
            guard let url = person.url as URL?, url.scheme?.lowercased() == "mailto",
                  let email = String(url.absoluteString.dropFirst(7)).removingPercentEncoding?.lowercased() else { continue }
            emails.insert(email)
            if let name = person.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty, !name.contains("@") {
                displayNames[email] = name
            }
        }
        addresses = emails
        names = displayNames
    }
}

struct RelatedMail: View {
    let entry: MeetingEntry
    @State private var address = ""
    @State private var suggestions: [String] = []
    @State private var messages: [MailHit] = []
    @State private var status = ""
    @State private var searching = false
    @State private var writing = false
    @State private var choosingEvent = false
    @State private var editingAddress = false
    @State private var query = ""

    private var key: String { "mailContact." + (entry.folder?.id ?? "\(entry.date.timeIntervalSince1970)/\(entry.title)") }
    @State private var events: [LinkedEvent] = []
    @State private var eventID = ""
    @State private var calendarAccess = CalendarTitles.allowed

    private var linkKey: String { MeetingPeople.linkKey(entry) }
    private var linked: LinkedEvent? { events.first { $0.id == eventID } }
    private func selectEvent(_ id: String) {
        eventID = id
        UserDefaults.standard.set(id, forKey: linkKey)
        suggestions = contacts()
        address = suggestions.first ?? ""
        messages = []; status = ""
    }
    private func loadEvents() {
        calendarAccess = CalendarTitles.allowed
        guard calendarAccess else { events = []; eventID = ""; return }
        let store = EKEventStore()
        let day = Calendar.current.startOfDay(for: entry.date)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        events = store.events(matching: store.predicateForEvents(withStart: day, end: end, calendars: nil))
            .compactMap(LinkedEvent.init).sorted { $0.startDate < $1.startDate }
        if let saved = UserDefaults.standard.string(forKey: linkKey) { eventID = saved; return }
        let overlap = events.filter { $0.startDate < entry.date.addingTimeInterval(max(entry.duration ?? 60, 60)) && $0.endDate > entry.date }
        let exact = overlap.filter { $0.title.caseInsensitiveCompare(entry.title) == .orderedSame }
        let candidates = exact.isEmpty ? overlap.filter { $0.hasGuests } : exact
        if candidates.count == 1 { selectEvent(candidates[0].id) }
    }
    @ViewBuilder private var eventPicker: some View {
        if calendarAccess {
            Button {
                query = ""; loadEvents(); choosingEvent = true
            } label: {
                HStack(spacing: 6) {
                    Text(linked?.title ?? "Link event…").lineLimit(2)
                    if let linked {
                        Text(linked.startDate.formatted(date: .omitted, time: .shortened))
                            .font(Theme.meta).foregroundStyle(Theme.ink3).fixedSize()
                    }
                }
            }.buttonStyle(.plain).help("Choose calendar event")
            .sheet(isPresented: $choosingEvent) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Link calendar event").font(Theme.heading)
                    TextField("Search events on " + entry.date.formatted(date: .abbreviated, time: .omitted), text: $query)
                    let matches = events.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.calendarName.localizedCaseInsensitiveContains(query) }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            if matches.isEmpty { Text("No matching events").foregroundStyle(.secondary) }
                            ForEach(matches) { event in
                                Button {
                                    selectEvent(event.id); choosingEvent = false
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(event.title).font(Theme.uiStrong)
                                            Text(event.startDate.formatted(date: .omitted, time: .shortened) + " · " + event.calendarName)
                                                .font(Theme.meta).foregroundStyle(Theme.ink2)
                                        }
                                        Spacer()
                                        if event.id == eventID { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                                    }.padding(.vertical, 8).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Divider()
                            }
                        }
                    }
                    HStack {
                        if !eventID.isEmpty { Button("Unlink") { selectEvent(""); choosingEvent = false } }
                        Spacer(); Button("Cancel") { choosingEvent = false }.keyboardShortcut(.cancelAction)
                    }
                }.padding(20).frame(width: 420, height: 360).background(Theme.canvas)
            }
        } else {
            CalendarConnectButton {
                Task {
                    if CalendarTitles.denied { NSWorkspace.shared.open(CalendarTitles.privacySettings) }
                    else { _ = await CalendarTitles.requestAccess(); loadEvents(); suggestions = contacts(); address = suggestions.first ?? "" }
                }
            }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
                MeetingProperty(name: "Calendar", icon: "calendar") { eventPicker }
                MeetingProperty(name: "People", icon: "person.2") {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(suggestions, id: \.self) { email in
                            Button { address = email; search() } label: {
                                HStack(spacing: 7) {
                                    Text(String(email.prefix(1)).uppercased())
                                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.accent)
                                        .frame(width: 19, height: 19).background(Theme.accent.opacity(0.14), in: Circle())
                                    Text(email).lineLimit(1).truncationMode(.middle)
                                    Image(systemName: "envelope").font(Theme.caption).foregroundStyle(Theme.ink3)
                                }
                            }.buttonStyle(.plain).help("View emails with " + email).disabled(searching)
                        }
                        if editingAddress {
                            HStack {
                                TextField("Email address", text: $address).onSubmit(search)
                                Button("Find email", action: search).disabled(searching || !valid)
                            }
                        } else {
                            Button(suggestions.isEmpty ? "Enter email…" : "Other address…") { editingAddress = true }
                                .buttonStyle(.plain).font(Theme.meta).foregroundStyle(Theme.ink2)
                        }
                    }
                }
                if entry.meetingFile != nil && !entry.isBusy {
                    MeetingProperty(name: "Writing", icon: "square.and.pencil") {
                        Button("Summary & follow-up…") { writing = true }.buttonStyle(.plain)
                    }
                    .sheet(isPresented: $writing) {
                        MeetingWriting(entry: entry, recipients: contacts())
                    }
                }
                if !status.isEmpty { Text(status).font(Theme.meta).foregroundStyle(.secondary) }
                ForEach(messages) { hit in
                    Button {
                        guard let encoded = ("<" + hit.id + ">").addingPercentEncoding(withAllowedCharacters: .alphanumerics),
                              let url = URL(string: "message://" + encoded), NSWorkspace.shared.open(url) else {
                            status = "Apple Mail could not open this message."; return
                        }
                    } label: { Label(hit.subject.isEmpty ? "(No subject)" : hit.subject, systemImage: "envelope").lineLimit(1) }
                    .buttonStyle(.link)
                }
        }.frame(maxWidth: .infinity, alignment: .leading).onAppear {
            loadEvents()
            suggestions = contacts()
            if linked != nil { address = suggestions.contains(address) ? address : suggestions.first ?? "" }
            else if address.isEmpty { address = UserDefaults.standard.string(forKey: key) ?? suggestions.first ?? "" }
        }.onChange(of: address) { messages = []; if !searching { status = "" } }
    }

    private var valid: Bool {
        address.trimmingCharacters(in: .whitespacesAndNewlines).range(of: #"^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$"#, options: .regularExpression) != nil
    }
    private func contacts() -> [String] {
        linked?.addresses.sorted() ?? MeetingPeople.contacts(entry)
    }

    private func search() {
        guard valid, !searching else { return }
        let email = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        UserDefaults.standard.set(email, forKey: key)
        messages = []; searching = true; status = "Searching recent Inbox and Sent messages…"
        Task {
            defer { searching = false }
            do {
                let hits = try await MailHit.find(email)
                guard address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == email else { return }
                messages = hits
                status = hits.isEmpty ? "No match in the latest 100 Inbox and 100 Sent messages." : "Recent messages with " + email
            } catch { status = error.localizedDescription }
        }
    }
}

private struct MailHit: Identifiable, Decodable, Sendable {
    let id: String
    let subject: String

    static func find(_ email: String) async throws -> [MailHit] {
        try await Task.detached {
            let process = Process(), output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-l", "JavaScript", "-e", script, "--", email]
            process.standardOutput = output
            process.standardError = output
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                let detail = String(decoding: data, as: UTF8.self)
                throw NSError(domain: "RelatedMail", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey:
                    detail.contains("-1743") ? "Allow OpenOats to control Mail in System Settings → Privacy & Security → Automation." : "Apple Mail search failed. " + detail])
            }
            return try JSONDecoder().decode([MailHit].self, from: data)
        }.value
    }

    private static let script = #"""
    function run(args) {
        const mail = Application("com.apple.mail"), wanted = args[0], found = new Map()
        function exact(value) {
            const match = String(value).match(/<([^<>]+)>\s*$/)
            return (match ? match[1] : String(value)).trim().toLowerCase() === wanted
        }
        for (const box of [mail.inbox, mail.sentMailbox]) {
            const rows = box.messages, count = Math.min(rows.length, 100)
            for (let i = 0; i < count; i++) {
                const m = rows[i]
                if (!exact(m.sender()) && ![m.toRecipients, m.ccRecipients, m.bccRecipients].some(r => r.address().some(exact))) continue
                const id = String(m.messageId() || "").replace(/^<|>$/g,"")
                if (id) found.set(id, {id, subject: m.subject() || "", date: Number(m.dateSent())})
            }
        }
        return JSON.stringify(Array.from(found.values()).sort((a,b) => b.date-a.date).slice(0,20))
    }
    """#
}

enum MeetingPeople {
    static func linkKey(_ entry: MeetingEntry) -> String {
        if let folder = entry.folder { return "calendarLink.recording." + folder.id }
        if let url = entry.meetingFile, let file = try? FileHandle(forReadingFrom: url) {
            defer { try? file.close() }
            let header = String(decoding: (try? file.read(upToCount: 8192)) ?? Data(), as: UTF8.self)
            if let line = header.components(separatedBy: "\n---").first?.components(separatedBy: "\n")
                .first(where: { $0.hasPrefix("x_openoats_meeting:") }) { return "calendarLink." + line }
        }
        return "calendarLink.mailContact." + (entry.folder?.id ?? "\(entry.date.timeIntervalSince1970)/\(entry.title)")
    }
    /// Imported meetings can identify attendees by name alone. Keep these out of mail addressing.
    static func participantNames(in markdown: String, title: String, knownEmails: Set<String>) -> Set<String> {
        var names = Set<String>()
        func add(_ raw: String) {
            let name = raw.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'")))
            let words = name.split(separator: " ")
            guard (1...5).contains(words.count), name.count > 1, name.count <= 80,
                  name.allSatisfy({ $0.isLetter || " .’'-".contains($0) }),
                  !["you", "me", "them", "speaker", "unknown", "other", "others", "participant", "none", "null"].contains(name.lowercased()),
                  !name.lowercased().hasPrefix("speaker ") else { return }
            names.insert(name)
        }
        let lines = markdown.components(separatedBy: .newlines)
        if lines.first == "---" {
            var inParticipants = false
            for line in lines.dropFirst() {
                if line == "---" { break }
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if inParticipants, trimmed.hasPrefix("- ") {
                    add(String(trimmed.dropFirst(2)))
                } else if !line.hasPrefix(" ") && !line.isEmpty {
                    let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                    inParticipants = parts.count == 2 && ["participants","attendees","invitees"].contains(parts[0].lowercased())
                    if inParticipants {
                        let value = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: " []"))
                        for item in value.components(separatedBy: ",") { add(item) }
                    }
                }
            }
        }
        if names.isEmpty && knownEmails.isEmpty {
            let pair = title.components(separatedBy: " - ").first ?? title
            let sides = pair.components(separatedBy: "<>")
            if sides.count == 2 { sides.forEach(add) }
        }
        return names
    }

    static func contacts(_ entry: MeetingEntry) -> [String] {
        var result = Set<String>()
        if let file = entry.meetingFile, let text = try? String(contentsOf: file, encoding: .utf8), text.hasPrefix("---\n"),
           let end = text.range(of: "\n---", range: text.index(text.startIndex, offsetBy: 3)..<text.endIndex) {
            var relevant = false
            for line in text[..<end.lowerBound].components(separatedBy: "\n") {
                if !line.hasPrefix(" ") && !line.hasPrefix("-") {
                    let field = line.prefix { $0 != ":" }.lowercased()
                    relevant = ["participant","attendee","invitee","organizer"].contains { field.contains($0) }
                }
                if relevant {
                    for match in line.matches(of: /[A-Za-z0-9._%+'-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/) { result.insert(String(match.output).lowercased()) }
                }
            }
        }
        return result.sorted()
    }
}
