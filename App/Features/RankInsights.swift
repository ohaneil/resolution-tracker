import Charts
import ResolveData
import ResolveDomain
import SwiftUI

struct RankView: View {
    @Environment(ResolveStore.self) private var store
    @State private var showAll = false
    @ScaledMetric(relativeTo: .footnote) private var tierWidth = 78.0
    var body: some View {
        let _ = store.revision
        let s = store.standing, lines = (try? store.recentLedger(limit: showAll ? nil : 6)) ?? [], history = ((try? store.rankHistory()) ?? [])
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack { VStack(alignment: .leading, spacing: 6) { Text(s.rank.name).font(.system(.largeTitle, weight: .bold)).scaleEffect(1.2, anchor: .leading).accessibilityAddTraits(.isHeader); Text("\(s.xp.formatted()) lifetime XP").foregroundStyle(Palette.secondary).accessibilityIdentifier("lifetime-xp") }; Spacer(); RankEmblem(rank: s.rank).frame(width: 132, height: 132) }
                    ProgressLine(value: s.progress, color: Palette.rank, height: 8)
                    HStack { Text(s.next == nil ? "Highest rank" : s.caption).fontWeight(.semibold); Spacer(); if let t = s.nextThreshold { Text(t.formatted()).foregroundStyle(Palette.secondary) } }.font(.subheadline).monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Tiers").font(.title3.bold())
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tierWidth))], spacing: 16) { ForEach(Tier.allCases, id: \.self) { t in let here = t == s.rank.tier
                        VStack(spacing: 4) { RankEmblem(rank: Rank(index: t.rawValue * 3)!).frame(width: 52, height: 52).accessibilityHidden(true); Text(t.name).fontWeight(here ? .bold : .regular); Text("\(store.ladder.tierStarts[t.rawValue].formatted()) XP").foregroundStyle(Palette.secondary) }.font(.footnote).accessibilityElement(children: .combine).accessibilityValue(here ? "Current tier" : "") } }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Recent XP").font(.title3.bold())
                    if lines.isEmpty { Text("Finish a quest and it will show up here with what it earned.").foregroundStyle(Palette.secondary) }
                    ForEach(lines, id: \.key) { l in HStack { VStack(alignment: .leading, spacing: 1) { Text(l.title); Text("\(l.isReversal ? "Undone" : l.kind.label), \(l.day.short)").font(.footnote).foregroundStyle(Palette.secondary) }; Spacer(); Text(l.delta, format: .number.sign(strategy: .always())).fontWeight(.semibold).monospacedDigit() }.frame(minHeight: 48).accessibilityElement(children: .combine) }
                    if !lines.isEmpty { Button(showAll ? "Show less" : "Show all") { showAll.toggle() }.buttonStyle(.plain).underline().frame(minHeight: 44) }
                }
                if !history.isEmpty { VStack(alignment: .leading, spacing: 4) { Text("Rank history").font(.title3.bold()); ForEach(history) { h in HStack(spacing: 12) { RankEmblem(rank: h.rank).frame(width: 40, height: 40).accessibilityHidden(true); Text(h.rank.name).fontWeight(.semibold); if h.corrected { Text("Corrected after an undo").font(.footnote).foregroundStyle(Palette.secondary) }; Spacer(); Text(h.at, format: .dateTime.month().day()).foregroundStyle(Palette.secondary) }.frame(minHeight: 50).accessibilityElement(children: .combine) } } }
            }.padding(20).frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
        }.background(Palette.paper).navigationTitle("").toolbarTitleDisplayMode(.inline)
    }
}
extension AwardKind { var label: String { switch self { case .routine: "Routine"; case .standard: "Standard quest"; case .major: "Major quest"; case .dailyPriorities: "Daily bonus"; case .weeklyTarget: "Weekly target"; case .weeklyReflection: "Weekly reflection"; case .milestone: "Milestone"; case .goal: "Yearly goal" } } }

struct InsightsView: View {
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @State private var weeks = 8
    private var heading: some View { Text("Insights").font(.largeTitle.bold()).lineLimit(1).accessibilityAddTraits(.isHeader) }
    private var period: some View { Picker("Period", selection: $weeks) { Text("4 weeks").tag(4); Text("8 weeks").tag(8); Text("6 months").tag(26) }.labelsHidden().fixedSize() }
    var body: some View {
        let _ = store.revision
        let stats = (try? store.weekStats(last: weeks)) ?? [], done = stats.reduce(0) { $0 + $1.completed }, due = stats.reduce(0) { $0 + $1.eligible }, cats = (try? store.categoryStats(from: store.today.startOfWeek.adding(days: -7 * (weeks - 1)))) ?? []
        let goals = (try? store.goals()) ?? [], target = (try? store.weeklyTarget(store.today))?.quests, week = (try? store.completedCount(week: store.today)) ?? 0
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                ViewThatFits(in: .horizontal) { HStack { heading; Spacer(); period }; VStack(alignment: .leading) { heading; period } }
                VStack(alignment: .leading, spacing: 8) {
                    Text("This week").font(.title3.bold())
                    Stepper(value: .init { target ?? max(3, week) } set: { n in app.attempt { try $0.setWeeklyTarget(n, week: store.today) } }, in: 3...100) { Text(target.map { "\(week) of \($0) quests" } ?? "\(week) quests. Set a target to earn 150 XP.") }
                    if let t = target { ProgressLine(value: min(1, Double(week) / Double(t)), height: 6) }
                }
                if done == 0 { Text("Once you've finished a few quests, this shows how your weeks are going.").foregroundStyle(Palette.secondary) } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Quests finished each week").font(.title3.bold())
                        Chart(stats) { s in BarMark(x: .value("Week", s.week.short), y: .value("Quests", s.completed), width: .ratio(0.7)).foregroundStyle(.primary).cornerRadius(3) }
                            .chartXAxis { AxisMarks { v in if weeks <= 8 || v.index % 5 == 0 { AxisValueLabel() } } }.chartYAxis { AxisMarks(position: .leading) { AxisGridLine().foregroundStyle(Palette.track); AxisValueLabel() } }.dynamicTypeSize(...DynamicTypeSize.large).frame(height: 200)
                    }
                    VStack(alignment: .leading, spacing: 6) { Text("Consistency").font(.title3.bold()); Text("You finished \(done) of \(due) planned quests.").font(.title2); Text("Skipped quests and rest days aren't counted. Moved quests count on their new day.").font(.subheadline).foregroundStyle(Palette.secondary) }
                    VStack(alignment: .leading, spacing: 12) { Text("By category").font(.title3.bold()); let top = cats.map(\.completed).max() ?? 1
                        ForEach(cats) { c in VStack(spacing: 5) { HStack { Text(c.name); Spacer(); Text("\(c.completed)").monospacedDigit().fontWeight(.semibold) }; ProgressLine(value: Double(c.completed) / Double(top), color: Palette.mark(c.color), height: 8) }.accessibilityElement(children: .combine) } }
                }
                VStack(alignment: .leading, spacing: 6) { Text("Achieved so far").font(.title3.bold()); Text("\(goals.filter(\.isCompleted).count) goals and \(goals.flatMap(\.milestones).filter(\.isDone).count) milestones") }
            }.padding(20).frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
        }.background(Palette.paper).navigationTitle("").toolbarTitleDisplayMode(.inline)
    }
}

struct ReflectionView: View {
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @State private var weekly = false
    @State private var offset = 0
    @State private var well = ""
    @State private var hard = ""
    @State private var next = ""
    @State private var saved = false
    var body: some View {
        let d = store.today.adding(days: weekly ? 7 * offset : offset)
        Form {
            SwiftUI.Section {
                Picker("Length", selection: $weekly) { Text("Day").tag(false); Text("Week").tag(true) }.pickerStyle(.segmented).labelsHidden()
                HStack { Button { offset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Earlier"); Spacer(); Text(weekly ? d.weekTitle : d.text(.dateTime.weekday(.wide).month().day())).fontWeight(.semibold); Spacer(); Button { offset += 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Later").disabled(offset >= 0) }.buttonStyle(.borderless)
            } footer: { Text(weekly ? "Optional. A weekly reflection earns 50 XP once." : "Optional, and only for you.") }
            SwiftUI.Section("What went well") { TextField("What went well", text: $well, axis: .vertical).lineLimit(3...10).labelsHidden() }
            SwiftUI.Section("What got in the way") { TextField("What got in the way", text: $hard, axis: .vertical).lineLimit(3...10).labelsHidden() }
            SwiftUI.Section("What's next") { TextField("What's next", text: $next, axis: .vertical).lineLimit(3...10).labelsHidden() }
            Button(saved ? "Saved" : "Save") { saved = app.attempt { try $0.saveReflection(d, weekly: weekly, wentWell: well, obstacles: hard, next: next) } }.disabled(saved || (well + hard + next).isEmpty)
        }
        .formStyle(.grouped).navigationTitle("Reflection").toolbarTitleDisplayMode(.inline)
        .task(id: "\(weekly)\(offset)") { let r = try? store.reflection(d, weekly: weekly); well = r?.wentWell ?? ""; hard = r?.obstacles ?? ""; next = r?.next ?? ""; saved = false }
        .onChange(of: weekly) { offset = 0 }.onChange(of: [well, hard, next]) { saved = false }
    }
}
