import Charts
import OatsCore
import SwiftUI

struct WeeklyMeetingHours: View {
    let entries: [MeetingEntry]
    @State private var selected: Date?

    struct Week: Identifiable {
        let start: Date
        var seconds: TimeInterval = 0
        var tracked = 0
        var missing = 0
        var id: Date { start }
    }

    static func weeks(_ entries: [MeetingEntry], now: Date, calendar: Calendar) -> [Week] {
        guard let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        var weeks = (-7...0).compactMap { offset in
            calendar.date(byAdding: .weekOfYear, value: offset, to: current).map { Week(start: $0) }
        }
        let indices = Dictionary(uniqueKeysWithValues: weeks.indices.map { (weeks[$0].start, $0) })
        for entry in entries where !entry.isBusy && entry.date <= now {
            guard let start = calendar.dateInterval(of: .weekOfYear, for: entry.date)?.start, let i = indices[start] else { continue }
            if let seconds = entry.duration, seconds.isFinite, seconds > 0 {
                weeks[i].seconds += seconds
                weeks[i].tracked += 1
            } else {
                weeks[i].missing += 1
            }
        }
        return weeks
    }

    var body: some View {
        let weeks = Self.weeks(entries, now: .now, calendar: .current)
        if let latest = weeks.last {
            let week = weeks.first { $0.start == selected } ?? latest
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Meeting hours").font(Theme.heading)
                    Spacer()
                    Text("Last 8 weeks").font(Theme.meta).foregroundStyle(Theme.ink2)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Duration.seconds(week.seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                        .font(Theme.display).monospacedDigit()
                    Text(week.id == latest.id ? "this week" : "week of " + week.start.formatted(.dateTime.month(.abbreviated).day()))
                        .font(Theme.ui).foregroundStyle(Theme.ink2)
                }
                Chart(weeks) { bucket in
                    BarMark(x: .value("Week", bucket.start, unit: .weekOfYear), y: .value("Hours", bucket.seconds / 3600), width: .ratio(0.55))
                        .cornerRadius(3)
                        .foregroundStyle(bucket.id == week.id ? Theme.accent : Theme.accent.opacity(0.45))
                        .accessibilityLabel("Week of " + bucket.start.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue(Duration.seconds(bucket.seconds).formatted(.units(allowed: [.hours, .minutes])))
                }
                .chartYScale(domain: 0...max(1, ceil((weeks.map(\.seconds).max() ?? 0) / 3600)))
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
                .chartXAxis {
                    AxisMarks(values: weeks.map(\.start)) { value in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: true)
                    }
                }
                .chartXSelection(value: Binding(get: { selected }, set: { date in
                    if let date { selected = Calendar.current.dateInterval(of: .weekOfYear, for: date)?.start }
                }))
                .frame(height: 110)
                if week.missing > 0 {
                    Text("\(week.missing) \(week.missing == 1 ? "meeting excluded" : "meetings excluded") this week because the duration is missing.")
                        .font(Theme.meta).foregroundStyle(Theme.ink2)
                }
            }.padding(16).background(Theme.sidebar, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
