import SwiftUI

struct WeekSchedule: View {
    let events: [LinkedEvent]
    @Binding var selectedDay: Date?
    let inspect: (LinkedEvent) -> Void
    @Namespace private var daySelection
    private let hourHeight: CGFloat = 44
    private let gutter: CGFloat = 46
    private var days: [Date] {
        let start = Calendar.current.startOfDay(for:.now)
        return (0..<7).compactMap { Calendar.current.date(byAdding:.day,value:$0,to:start) }
    }
    private func interval(_ day:Date) -> DateInterval { Calendar.current.dateInterval(of:.day,for:day)! }
    private func minutes(_ date:Date) -> Int {
        let c = Calendar.current.dateComponents([.hour,.minute],from:date)
        return (c.hour ?? 0)*60 + (c.minute ?? 0)
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:0) {
                Color.clear.frame(width:gutter)
                ForEach(days,id:\.self) { day in
                    let today = Calendar.current.isDateInToday(day)
                    Button { withAnimation(Theme.navigationSpring) { selectedDay = selectedDay == day ? nil : day } } label: {
                        VStack(spacing:2) {
                            Text(today ? "Today" : day.formatted(.dateTime.weekday(.abbreviated))).font(Theme.caption)
                            Text(day.formatted(.dateTime.day())).font(.system(size:16,weight:.medium))
                                .foregroundStyle(today ? .white : Theme.ink)
                                .frame(width:26,height:26).background(today ? Theme.today : .clear,in:Circle())
                        }.frame(maxWidth:.infinity).padding(.vertical,4)
                            .background {
                                if selectedDay == day {
                                    if Theme.reduceMotion { Rectangle().fill(Theme.raised) }
                                    else { Rectangle().fill(Theme.raised).matchedGeometryEffect(id:"selectedDay",in:daySelection) }
                                }
                            }
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            .frame(height:48)
            Divider()
            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    HStack(alignment:.top,spacing:0) {
                        VStack(spacing:0) {
                            ForEach(0..<24,id:\.self) { hour in
                                Text(String(format:"%02d:00",hour)).font(.system(size:10)).monospacedDigit()
                                    .foregroundStyle(Theme.ink2).frame(width:gutter-6,height:hourHeight,alignment:.topTrailing)
                                    .padding(.trailing,6).id(hour)
                            }
                        }
                        ForEach(days,id:\.self) { day in column(day) }
                    }
                }.onAppear { reader.scrollTo(max(0,(events.first.map { minutes($0.startDate)/60 } ?? 9)-1),anchor:.top) }
            }.frame(height:220)
        }.background(Theme.canvas).overlay { Rectangle().strokeBorder(Theme.line) }
    }
    // Connected overlap groups share one width. Reuse a lane as soon as its event ends.
    private func lanes(_ items:[LinkedEvent]) -> [String:(Int,Int)] {
        var result: [String:(Int,Int)] = [:]
        var ends: [Date] = []
        var group: [(String,Int)] = []
        func flush() {
            for (id,lane) in group { result[id] = (lane,ends.count) }
            ends.removeAll(); group.removeAll()
        }
        for item in items.sorted(by:{ $0.startDate < $1.startDate }) {
            if ends.allSatisfy({ $0 <= item.startDate }) { flush() }
            let lane = ends.firstIndex(where:{ $0 <= item.startDate }) ?? ends.count
            if lane == ends.count { ends.append(item.endDate) } else { ends[lane] = item.endDate }
            group.append((item.id,lane))
        }
        flush()
        return result
    }
    private func column(_ day:Date) -> some View {
        let bounds = interval(day)
        let items = events.filter { $0.endDate > bounds.start && $0.startDate < bounds.end }
        let placements = lanes(items)
        return GeometryReader { geo in
            ZStack(alignment:.topLeading) {
                VStack(spacing:0) {
                    ForEach(0..<24,id:\.self) { _ in
                        Rectangle().fill(Theme.line).frame(height:1)
                        Color.clear.frame(height:hourHeight-1)
                    }
                }
                Rectangle().fill(Theme.line).frame(width:1)
                if Calendar.current.isDateInToday(day) {
                    Rectangle().fill(Theme.today).frame(height:1)
                        .offset(y:CGFloat(minutes(.now))*hourHeight/60).allowsHitTesting(false)
                }
                ForEach(items) { event in
                    let (lane,count) = placements[event.id] ?? (0,1)
                    let width = geo.size.width / CGFloat(count)
                    let start = minutes(max(bounds.start,event.startDate))
                    let end = event.endDate >= bounds.end ? 1440 : minutes(event.endDate)
                    tile(event)
                        .frame(width:max(1,width-2),height:max(12,CGFloat(end-start)*hourHeight/60-1))
                        .offset(x:CGFloat(lane)*width+1,y:CGFloat(start)*hourHeight/60)
                }
            }
        }.frame(height:24*hourHeight)
    }
    private func tile(_ event: LinkedEvent) -> some View {
        Button { inspect(event) } label: {
            Text(event.title).font(.system(size:11,weight:.medium)).lineLimit(2)
                .padding(3).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                .background(event.calendarColor.opacity(0.20))
                .overlay(alignment:.leading) { Rectangle().fill(event.calendarColor).frame(width:2) }
                .clipShape(RoundedRectangle(cornerRadius:3))
        }.buttonStyle(.plain).help(event.title + " · " + event.startDate.formatted())
    }
}
