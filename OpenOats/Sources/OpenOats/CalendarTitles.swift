import EventKit
import OatsCore

/// Names a Meeting after the calendar event it happened in. Optional: only with the setting on and full calendar
/// access, read on this Mac, never sent anywhere. Access is asked for only when the user turns the setting on.
enum CalendarTitles {
    /// Re-read every time: the user can change it in System Settings at any moment, and a denial is never asked again.
    static var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    static var denied: Bool { [.denied, .restricted].contains(EKEventStore.authorizationStatus(for: .event)) }

    static let privacySettings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!

    /// Shows the system prompt the first time; afterwards returns the saved answer.
    static func requestAccess() async -> Bool {
        (try? await EKEventStore().requestFullAccessToEvents()) ?? false
    }

    fileprivate static let callHosts = ["meet.google.com", "zoom.us", "teams.microsoft.com", "teams.live.com", "webex.com",
                                    "whereby.com", "around.co", "facetime.apple.com"]
    private static let linkDetector = try? NSDataDetector(types:NSTextCheckingResult.CheckingType.link.rawValue)
    static func joinURL(for event: EKEvent) -> URL? {
        let text = [event.location,event.notes].compactMap { $0 }.joined(separator:"\n")
        let detected = linkDetector?.matches(in:text,range:NSRange(text.startIndex...,in:text)).compactMap(\.url) ?? []
        return ([event.url].compactMap { $0 } + detected).first(where: isJoinLink)
    }

    private static func isJoinLink(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(), ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return false }
        let path = url.path.lowercased()
        if host == "meet.google.com" {
            return path.range(of: #"^/(?:[a-z]{3}-[a-z]{4}-[a-z]{3}|lookup/[^/]+)/?$"#, options: .regularExpression) != nil
        }
        if host == "zoom.us" || host.hasSuffix(".zoom.us") {
            return path.range(of: #"^/(?:j/[0-9]+|wc/[0-9]+/join|my/[^/]+|s/[0-9]+)/?$"#, options: .regularExpression) != nil
        }
        if ["teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft"].contains(host) {
            return ["/l/meetup-join/", "/meet/"].contains { path.hasPrefix($0) && path.count > $0.count }
        }
        if host == "webex.com" || host.hasSuffix(".webex.com") {
            return path.range(of: #"/(?:meet|join)/[^/]+"#, options: .regularExpression) != nil ||
                (path.hasSuffix("/j.php") && URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name.uppercased() == "MTID" && $0.value?.isEmpty == false } == true)
        }
        if host == "facetime.apple.com" { return path == "/join" && url.query != nil }
        if host == "around.co" || host == "www.around.co" { return path.hasPrefix("/r/") && path.count > 3 }
        if host == "whereby.com" || host.hasSuffix(".whereby.com") {
            let parts = path.split(separator: "/")
            return parts.count == 1 && !["pricing", "information", "login", "signup", "blog", "support"].contains(String(parts[0]))
        }
        return false
    }

    /// The event title for a recording, or nil. A fresh store each time, so calendars added since are seen.
    static func title(for recording: DateInterval) -> String? {
        guard allowed, recording.duration > 0 else { return nil }
        let store = EKEventStore()
        let events = store.events(matching: store.predicateForEvents(withStart: recording.start, end: recording.end, calendars: nil))
        return CalendarEvent.title(for: recording, in: events.compactMap(CalendarEvent.init))
    }
}

extension CalendarEvent {
    /// nil for events that can't be the meeting: all-day, cancelled, or declined.
    init?(_ event: EKEvent) {
        let me = event.attendees?.first(where: \.isCurrentUser)
        guard !event.isAllDay, event.status != .canceled, me?.participantStatus != .declined else { return nil }
        let others = event.attendees?.contains { !$0.isCurrentUser } ?? false
        let text = [event.location, event.notes].compactMap { $0?.lowercased() }.joined(separator: " ")
        let link = event.url != nil || CalendarTitles.callHosts.contains { text.contains($0) }
        self.init(title: event.title ?? "", start: event.startDate, end: event.endDate, withOthers: others || link)
    }


}
