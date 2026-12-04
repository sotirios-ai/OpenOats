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
        var weeks = (-4...4).compactMap { offset in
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
        if weeks.count == 9 {
            let current = weeks[4]
            let week = weeks.first { $0.start == selected } ?? current
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Meeting hours").font(Theme.heading)
                    Spacer()
                    Text("4 weeks before and after").font(Theme.meta).foregroundStyle(Theme.ink2)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Duration.seconds(week.seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                        .font(Theme.display).monospacedDigit()
                    Text(week.id == current.id ? "this week" : "week of " + week.start.formatted(.dateTime.month(.abbreviated).day()))
                        .font(Theme.ui).foregroundStyle(Theme.ink2)
                }
                Chart(Array(weeks.enumerated()), id: \.element.id) { index, bucket in
                    if bucket.id == current.id {
                        RuleMark(x: .value("Current week", index))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .foregroundStyle(Theme.accent.opacity(0.7))
                    }
                    BarMark(x: .value("Week", index), y: .value("Hours", bucket.seconds / 3600), width: .ratio(0.55))
                        .cornerRadius(3)
                        .foregroundStyle(bucket.id == week.id ? Theme.accent : Theme.accent.opacity(0.55))
                        .accessibilityLabel("Week of " + bucket.start.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue(Duration.seconds(bucket.seconds).formatted(.units(allowed: [.hours, .minutes])))
                }
                .chartXScale(domain: -0.5...8.5)
                .chartYScale(domain: 0...max(1, ceil((weeks.map(\.seconds).max() ?? 0) / 3600)))
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
                .chartXAxis {
                    AxisMarks(values: Array(weeks.indices)) { value in
                        if let index = value.as(Int.self), weeks.indices.contains(index) {
                            AxisValueLabel {
                                if index == 4 { Text("This week").foregroundStyle(Theme.accent) }
                                else { Text(weeks[index].start, format: .dateTime.month(.abbreviated).day()) }
                            }
                        }
                    }
                }
                .chartOverlay { proxy in
                    GeometryReader { geometry in
                        if let frame = proxy.plotFrame {
                            let plot = geometry[frame]
                            HStack(spacing: 0) {
                                ForEach(weeks) { bucket in
                                    Button { selected = bucket.start } label: {
                                        Rectangle().fill(Color.clear).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(bucket.start > current.start)
                                    .accessibilityLabel("Select week of " + bucket.start.formatted(date: .abbreviated, time: .omitted))
                                    .help(bucket.start > current.start ? "Upcoming week" : bucket.start.formatted(date: .abbreviated, time: .omitted) + " · " +
                                        Duration.seconds(bucket.seconds).formatted(.units(allowed: [.hours, .minutes])))
                                }
                            }
                            .frame(width: plot.width, height: geometry.size.height)
                            .offset(x: plot.minX)
                        }
                    }
                }
                .frame(height: 110)
                Text(week.tracked == 1 ? "1 meeting with a recorded duration" : "\(week.tracked) meetings with recorded durations")
                    .font(Theme.meta).foregroundStyle(Theme.ink2)
                if week.missing > 0 {
                    Text("\(week.missing) \(week.missing == 1 ? "meeting excluded" : "meetings excluded") because the duration is missing.")
                        .font(Theme.meta).foregroundStyle(Theme.ink2)
                }
            }.padding(16).background(Theme.sidebar, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line).allowsHitTesting(false) }
        }
    }
}
