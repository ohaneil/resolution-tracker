import ResolveData
import ResolveDomain
import SwiftUI

struct CalendarView: View {
    private enum Mode: String, CaseIterable { case week = "Week", day = "Day" }
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @State private var mode = Mode.week
    @State private var day: Day?
    var body: some View {
        let _ = store.revision
        let d = day ?? store.today
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ViewThatFits(in: .horizontal) { HStack(alignment: .firstTextBaseline) { title(d); Spacer(minLength: 12); picker }; VStack(alignment: .leading, spacing: 10) { title(d); picker } }
                if mode == .week { WeekView(day: d) { day = $0; mode = .day } } else { DayTimeline(day: d) { day = $0 } }
            }.padding(20)
        }
        .background(Palette.paper).navigationTitle("").toolbarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .navigation) {
            Button("Previous \(mode.rawValue.lowercased())", systemImage: "chevron.left") { move(-1) }.keyboardShortcut(.leftArrow)
            Button("Today") { day = nil }.disabled(day == nil || day == store.today)
            Button("Next \(mode.rawValue.lowercased())", systemImage: "chevron.right") { move(1) }.keyboardShortcut(.rightArrow)
        } }
        .task(id: d.startOfWeek) { app.attempt { try $0.generate(from: d.startOfWeek, through: d.startOfWeek.adding(days: 6)) } }
    }
    private func move(_ n: Int) { day = (day ?? store.today).adding(days: mode == .week ? 7 * n : n) }
    private var picker: some View { Picker("View", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden().frame(width: 140) }
    private func title(_ d: Day) -> some View { Text(mode == .week ? d.weekTitle : d.weekdayName).font(.system(.largeTitle, weight: .heavy)).tracking(-1).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
}

private struct WeekView: View {
    let day: Day, open: (Day) -> Void
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    var body: some View {
        let w = day.week, all = (try? store.items(from: w[0], through: w[6])) ?? [], goals = ((try? store.goals()) ?? []).filter { $0.status == .active }
        #if os(macOS)
        VStack(alignment: .leading, spacing: 28) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(w, id: \.self) { d in
                    VStack(alignment: .leading, spacing: 6) {
                        Button { open(d) } label: { HStack(spacing: 7) { Text(d.text(.dateTime.weekday(.abbreviated))).foregroundStyle(Palette.secondary); number(d) }.fontWeight(.semibold) }.buttonStyle(.plain)
                        ForEach(due(d, goals), id: \.self) { Label($0, systemImage: "flag.fill").font(.caption.weight(.semibold)).lineLimit(2) }
                        ForEach(all.filter { $0.day == d }) { q in q.difficulty == .routine ? AnyView(quiet(q)) : AnyView(block(q, height: 44 + CGFloat(min(q.duration ?? 30, 180)) * 0.45)) }
                        if isRest(d) { restLabel }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 320, alignment: .topLeading).contentShape(.rect)
                    .dropDestination(for: String.self) { ids, _ in guard let id = ids.first else { return false }; return app.attempt { try $0.reschedule(id, to: d) } }
                }
            }
            if !goals.isEmpty { YearTimeline(goals: goals, today: store.today) }
        }
        #else
        VStack(alignment: .leading, spacing: 14) {
            ForEach(w, id: \.self) { d in let mine = all.filter { $0.day == d }, routines = mine.filter { $0.difficulty == .routine }
                HStack(alignment: .top, spacing: 10) {
                    Button { open(d) } label: { VStack(spacing: 2) { Text(d.text(.dateTime.weekday(.abbreviated))).font(.footnote).foregroundStyle(Palette.secondary); number(d).font(.title3.bold()) }.frame(minWidth: 44, minHeight: 44).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Open \(d.text(.dateTime.weekday(.wide).month().day()))")
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(due(d, goals), id: \.self) { Label($0, systemImage: "flag.fill").font(.footnote.weight(.semibold)) }
                        ForEach(mine.filter { $0.difficulty != .routine }) { block($0, height: 44) }
                        if isRest(d) { restLabel }
                        if !routines.isEmpty { Button { open(d) } label: { Text(routineText(routines, d)).font(.footnote).foregroundStyle(Palette.secondary).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain) }
                        if mine.isEmpty, !isRest(d) { Text("Nothing planned").font(.subheadline).foregroundStyle(Palette.secondary).frame(minHeight: 44) }
                    }
                }
                .dropDestination(for: String.self) { ids, _ in guard let id = ids.first else { return false }; return app.attempt { try $0.reschedule(id, to: d) } }
            }
        }
        #endif
    }
    private func isRest(_ d: Day) -> Bool { (try? store.isRest(d)) ?? false }
    private var restLabel: some View { Label("Rest day", systemImage: "moon").font(.subheadline).foregroundStyle(Palette.secondary).frame(minHeight: 36) }
    private func routineText(_ r: [QuestItem], _ d: Day) -> String { let n = r.filter(\.isDone).count, word = r.count == 1 ? "routine" : "routines"; return n == 0 ? "\(r.count) \(word)" : n == r.count ? "\(n) \(word) done" : "\(n) of \(r.count) \(word) done" }
    private func due(_ d: Day, _ goals: [GoalItem]) -> [String] { goals.filter { $0.target == d }.map { "Due: \($0.title)" } + goals.flatMap(\.milestones).filter { $0.target == d && !$0.isDone }.map(\.title) }
    private func number(_ d: Day) -> some View { let on = d == store.today; return Text("\(d.dayOfMonth)").monospacedDigit().foregroundStyle(on ? Palette.paper : .primary).frame(minWidth: 30, minHeight: 30).background(on ? Color.primary : .clear, in: .circle) }
    #if os(macOS)
    private let inset: CGFloat = 8   // day columns are narrow, so the words get the room
    #else
    private let inset: CGFloat = 12
    #endif
    private func block(_ q: QuestItem, height: CGFloat) -> some View {
        Button { app.selectedQuest = q.id } label: {
            HStack(alignment: .firstTextBaseline) { Text(q.title).strikethrough(q.isDone).multilineTextAlignment(.leading); Spacer(minLength: 0)
                #if os(iOS)
                if q.isDone { Image(systemName: "checkmark") } else if q.status == .skipped { Image(systemName: "minus") }
                #endif
            }
                .font(.subheadline.weight(.semibold)).padding(.horizontal, inset).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: height, alignment: height > 44 ? .topLeading : .leading)
                .modifier(Block(quest: q))
        }.buttonStyle(PressStyle()).questActions(q).draggable(q.id).accessibilityValue([q.detail, q.isDone ? "Done" : q.status == .skipped ? "Skipped" : "To do"].joined(separator: ", "))
    }
    private func quiet(_ q: QuestItem) -> some View {
        Button { app.selectedQuest = q.id } label: { Text(q.title).font(.callout).strikethrough(q.isDone).foregroundStyle(q.status == .pending ? .primary : Palette.secondary).padding(.horizontal, inset).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain).questActions(q).draggable(q.id)
    }
}

private struct Block: ViewModifier {
    let quest: QuestItem
    func body(content: Content) -> some View {
        if quest.status == .pending { #if os(macOS)
            content.poster(quest.color, radius: 14, art: CGSize(width: 190, height: 120), shift: CGSize(width: 48, height: 26))   // narrow columns: the drawing stays in the corner
            #else
            content.poster(quest.color, radius: 14, art: CGSize(width: 230, height: 110))
            #endif
        } else { content.foregroundStyle(Palette.secondary).background(Palette.fill, in: .rect(cornerRadius: 14)) }
    }
}

/// The hour-by-hour list, with a red line at the current time.
private struct DayTimeline: View {
    let day: Day, pick: (Day) -> Void
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @ScaledMetric(relativeTo: .footnote) private var timeWidth = 62.0
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        let items = (try? store.items(from: day, through: day)) ?? [], rest = (try? store.isRest(day)) ?? false
        VStack(alignment: .leading, spacing: 4) {
            Text("\(day.monthDay). \(items.isEmpty ? (rest ? "Rest day" : "Nothing planned") : "\(items.filter(\.isDone).count) of \(items.count) done")").foregroundStyle(Palette.secondary)
            HStack(spacing: 0) {
                ForEach(day.week, id: \.self) { d in let on = d == day, r = (try? store.isRest(d)) ?? false
                    Button { pick(d) } label: {
                        VStack(spacing: 4) { Text(d.text(.dateTime.weekday(.narrow))).font(.footnote).foregroundStyle(Palette.secondary)
                            Group { if r && !on { Image(systemName: "moon") } else { Text("\(d.dayOfMonth)").fontWeight(.semibold) } }.foregroundStyle(on ? Palette.paper : r ? Palette.secondary : .primary).frame(width: 36, height: 36).background(on ? Color.primary : .clear, in: .circle) }
                        .frame(maxWidth: .infinity, minHeight: 60).contentShape(.rect)
                    }.buttonStyle(.plain).accessibilityLabel(d.text(.dateTime.weekday(.wide).month().day()) + (r ? ", rest day" : "")).accessibilityAddTraits(on ? .isSelected : [])
                }
            }.frame(maxWidth: 480).padding(.vertical, 8).dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // seven columns have to fit
            TimelineView(.everyMinute) { t in
                let now = minute(t.date), showNow = day == store.today, before = items.filter { ($0.minute ?? 1_440) <= now }, after = items.filter { ($0.minute ?? 1_440) > now }
                VStack(spacing: 2) { if showNow { rows(before); nowLine(now); rows(after) } else { rows(items) } }
            }
            HStack { Button("Add a quest", systemImage: "plus") { app.newQuest(on: day) }; Spacer(); Button(rest ? "End rest day" : "Make a rest day", systemImage: rest ? "sun.max" : "moon") { app.attempt { try $0.setRest(day, !rest) } } }.buttonStyle(.plain).font(.subheadline).foregroundStyle(Palette.secondary).frame(minHeight: 44).padding(.top, 10)
            #if os(iOS)
            RankLine().padding(.top, 12)
            #endif
        }.frame(maxWidth: 720, alignment: .leading)
    }
    private func minute(_ d: Date) -> Int { let c = Calendar.current.dateComponents([.hour, .minute], from: d); return c.hour! * 60 + c.minute! }
    private func nowLine(_ m: Int) -> some View {
        HStack(spacing: 8) { Text(clock(m)).font(.footnote.weight(.semibold)).lineLimit(1).fixedSize(); Capsule().frame(height: 2) }.foregroundStyle(Palette.now).frame(minHeight: 22).accessibilityElement(children: .ignore).accessibilityLabel("Now, \(clock(m))")
    }
    private func rows(_ items: [QuestItem]) -> some View {
        // At the largest text sizes the time sits above the quest, so words have room.
        let row = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        return ForEach(items) { q in let big = q.difficulty != .routine
            row {
                Text(q.minute.map(clock) ?? "Any time").font(.footnote).monospacedDigit().foregroundStyle(Palette.secondary).frame(width: timeWidth, alignment: .leading)
                HStack(spacing: 6) {
                    Button { app.selectedQuest = q.id } label: {
                        VStack(alignment: .leading, spacing: 2) { Text(q.title).font(big ? .headline.weight(.bold) : .body).strikethrough(q.isDone).foregroundStyle(big ? .white : q.status == .pending ? .primary : Palette.secondary).multilineTextAlignment(.leading)
                            if big { Text([q.category, "\(q.xp) XP"].compactMap(\.self).joined(separator: ", ")).font(.subheadline) } }
                        .frame(maxWidth: .infinity, minHeight: q.difficulty == .major ? 74 : big ? 50 : 40, alignment: .leading).contentShape(.rect)
                    }.buttonStyle(.plain)
                    CheckButton(quest: q, tint: Palette.mark(q.color), poster: big ? q.color : nil)
                }.padding(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 8)).modifier(Slot(color: big ? q.color : nil))
            }.questActions(q)
            .padding(.bottom, 5)
        }
    }
}

private struct Slot: ViewModifier {
    let color: String?
    func body(content: Content) -> some View { if let color { content.poster(color, radius: 18, art: CGSize(width: 300, height: 130)) } else { content.background(Palette.fill, in: .rect(cornerRadius: 18)) } }
}

/// Goals across the year. Solid is progress; the red line is today.
struct YearTimeline: View {
    let goals: [GoalItem], today: Day
    var body: some View {
        let jan = Day(year: today.year, month: 1, day: 1)!, len = Double(jan.days(until: Day(year: today.year + 1, month: 1, day: 1)!))
        let x = { (d: Day) in min(1, max(0, Double(jan.days(until: d)) / len)) }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) { Text("Goals in \(String(today.year))").font(.title3.bold()).frame(width: 200, alignment: .leading); ForEach(1...12, id: \.self) { Text(Calendar.current.shortMonthSymbols[$0 - 1]).font(.footnote).foregroundStyle(Palette.secondary).frame(maxWidth: .infinity, alignment: .leading) } }
            ForEach(goals) { g in
                HStack(spacing: 0) {
                    Text(g.title).fontWeight(.semibold).lineLimit(1).frame(width: 190, alignment: .leading).padding(.trailing, 10)
                    GeometryReader { p in let a = x(g.start), b = max(a + 0.02, g.target.map(x) ?? 1), w = (b - a) * p.size.width
                        Capsule().fill(Palette.block(g.color).opacity(0.22)).overlay(alignment: .leading) { Rectangle().fill(Palette.block(g.color).opacity(g.progress.fraction == nil ? 0.5 : 1)).frame(width: w * (g.progress.fraction ?? min(1, max(0, (x(today) - a) / (b - a))))) }.clipShape(.capsule).frame(width: w).offset(x: a * p.size.width)
                        Rectangle().fill(Palette.now).frame(width: 2, height: 28).offset(x: x(today) * p.size.width, y: -4)
                    }.frame(height: 20)
                }.accessibilityElement(children: .ignore).accessibilityLabel("\(g.title). \(g.evidence)")
            }
        }
    }
}
