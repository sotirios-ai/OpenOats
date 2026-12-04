import Charts
import OatsCore
import SwiftUI

struct WeeklyMeetingHours: View {
    let intervals: [DateInterval]
    @State private var selected: Date?

    struct Week: Identifiable {
        let start: Date
        var seconds: TimeInterval = 0
        var tracked = 0
        var id: Date { start }
    }

    static func weeks(_ intervals: [DateInterval], now: Date, calendar: Calendar) -> [Week] {
        guard let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        var weeks = (-4...4).compactMap { offset in
            calendar.date(byAdding: .weekOfYear, value: offset, to: current).map { Week(start: $0) }
        }
        for i in weeks.indices {
            guard let span = calendar.dateInterval(of: .weekOfYear, for: weeks[i].start) else { continue }
            for event in intervals {
                guard let overlap = span.intersection(with: event), overlap.duration > 0 else { continue }
                weeks[i].seconds += overlap.duration
                weeks[i].tracked += 1
            }
        }
        return weeks
    }

    var body: some View {
        let weeks = Self.weeks(intervals, now: .now, calendar: .current)
        if weeks.count == 9 {
            let current = weeks[4]
            let week = weeks.first { $0.start == selected } ?? current
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Meeting hours").font(Theme.heading)
                    Spacer()
                    Text("Scheduled · Calendar").font(Theme.meta).foregroundStyle(Theme.ink2)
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
                                    .accessibilityLabel("Select week of " + bucket.start.formatted(date: .abbreviated, time: .omitted))
                                    .help(bucket.start.formatted(date: .abbreviated, time: .omitted) + " · " +
                                        Duration.seconds(bucket.seconds).formatted(.units(allowed: [.hours, .minutes])))
                                }
                            }
                            .frame(width: plot.width, height: geometry.size.height)
                            .offset(x: plot.minX)
                        }
                    }
                }
                .frame(height: 110)
                Text(week.tracked == 1 ? "1 scheduled meeting" : "\(week.tracked) scheduled meetings")
                    .font(Theme.meta).foregroundStyle(Theme.ink2)
            }.padding(16).background(Theme.sidebar, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line).allowsHitTesting(false) }
        }
    }
}
