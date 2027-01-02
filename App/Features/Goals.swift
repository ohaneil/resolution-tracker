import ResolveData
import ResolveDomain
import SwiftUI

struct GoalsView: View {
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @State private var filter = ItemStatus.active
    /// Grows with the text size, so large text gets one full-width column.
    @ScaledMetric(relativeTo: .headline) private var posterWidth = 155.0
    #if os(macOS)
    private static let mac = true
    #else
    private static let mac = false
    #endif
    var body: some View {
        let _ = store.revision
        let goals = ((try? store.goals()) ?? []).filter { $0.status == filter }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack { Text("Goals").font(.system(.largeTitle, weight: .heavy)).tracking(-1).accessibilityAddTraits(.isHeader); Spacer(); Button("New goal") { app.newGoal() }.buttonStyle(.borderedProminent).tint(.primary).foregroundStyle(Palette.paper).accessibilityIdentifier("new-goal") }
                Picker("Show", selection: $filter) { Text("Active").tag(ItemStatus.active); Text("Completed").tag(ItemStatus.completed); Text("Archived").tag(ItemStatus.archived) }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 420).fixedSize(horizontal: Self.mac, vertical: false)
                if goals.isEmpty { Text(filter == .active ? "No active goals. Add one when you know what you want this year to be about." : filter == .completed ? "Goals you finish will be kept here." : "Archived goals keep their history here.").foregroundStyle(Palette.secondary) }
                if let first = goals.first { link(first, wide: true) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.mac ? 200 : posterWidth), spacing: 10)], spacing: 10) { ForEach(goals.dropFirst()) { link($0, wide: false) } }
            }.padding(20).frame(maxWidth: 1_000, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.paper).navigationTitle("").toolbarTitleDisplayMode(.inline)
    }
    private func link(_ g: GoalItem, wide: Bool) -> some View {
        NavigationLink { GoalDetail(id: g.id) } label: {
            VStack(alignment: .leading, spacing: 18) {
                Text(g.figure(today: store.today)).font(.system(size: 42, weight: .heavy, design: .rounded)).tracking(-1.5).minimumScaleFactor(0.6).lineLimit(1)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 3) { Text(g.title).font(.headline.weight(.bold)).multilineTextAlignment(.leading); Text(g.caption(shown: g.figure(today: store.today))).font(.subheadline); if let f = g.progress.fraction { Meter(value: f).padding(.top, 7) } }
            }.padding(18).frame(maxWidth: .infinity, minHeight: wide ? 178 : 205, alignment: .topLeading).contentShape(.rect).poster(g.color, art: wide ? CGSize(width: 350, height: 200) : CGSize(width: 190, height: 215), fade: wide ? .side : .down)
        }.buttonStyle(PressStyle()).accessibilityElement(children: .combine)
    }
}
extension GoalItem {
    /// Small whole-number goals, like badges, are drawn as dots.
    var counts: Bool { if case .metric(_, let s, let t, _) = progress { s == 0 && t == t.rounded() && t > 1 && t <= 60 } else { false } }
    var number: String { switch progress { case .metric(let c, _, _, _): c.formatted(); case .milestones(let d, let n): "\(d)/\(n)"; case .none: "" } }
    func figure(today: Day) -> String { if status == .active, let t = target, (0...45).contains(today.days(until: t)) { let n = today.days(until: t); return "\(n) \(n == 1 ? "day" : "days")" }; return number }
    /// The line under the big number. `shown` is that number, so it isn't said twice.
    func caption(shown: String) -> String {
        switch progress {
        case .metric(let c, _, let t, let u): "\(shown == c.formatted() ? (counts ? "of" : "Target") : "\(c.formatted()) of") \(t.formatted())\(u.isEmpty ? "" : " \(u)")"
        case .milestones(let d, let n): shown.contains("/") ? "milestones done" : "\(d) of \(n) milestones"
        case .none: target.map { "Due \($0.short)" } ?? "No number set"
        }
    }
    var evidence: String {
        let due = target.map { ", \($0.short)" } ?? ""
        return switch progress {
        case .metric(let c, let s, let t, let u): "\(c.formatted()) now, from \(s.formatted()) to \(t.formatted())\(u.isEmpty ? "" : " \(u)")\(due)"
        case .milestones(let d, let n): "\(d) of \(n) milestones\(due)"
        case .none: "No number set\(due)"
        }
    }
}

struct GoalDetail: View {
    let id: UUID
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @State private var stone: StoneDraft?
    @State private var metric = ""
    @State private var confirm = false
    struct StoneDraft: Identifiable { var id = UUID(), existing: UUID?, title = "", criteria = "", target: Day?, earnsXP = true }
    var body: some View {
        let _ = store.revision
        if let g = ((try? store.goals()) ?? []).first(where: { $0.id == id }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    hero(g)
                    if !g.notes.isEmpty { Text(g.notes).textSelection(.enabled).panel() }
                    // Charts beside the lists when there's room.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 14) { VStack(spacing: 14) { chart(g); work(g) }.frame(minWidth: 360); milestones(g).frame(minWidth: 320) }
                        VStack(spacing: 14) { chart(g); milestones(g); work(g) }
                    }
                    Button { if g.status == .completed { app.attempt { try $0.setGoalCompleted(id, false) } } else { confirm = true } } label: { Text(g.status == .completed ? "Mark as not finished" : g.progress.fraction == 1 ? "You got there. Complete this goal" : "Complete goal").frame(maxWidth: .infinity, minHeight: 28) }
                        .buttonStyle(.borderedProminent).tint(.primary).foregroundStyle(Palette.paper).disabled(g.status == .archived)
                }.padding(20).frame(maxWidth: 1_000, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Palette.paper).navigationTitle("").toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem { Menu("Options", systemImage: "ellipsis") {
                Button("Edit goal") { app.attempt { if let d = try $0.goalDraft(id) { app.editor = .goal(d, id) } } }
                Button("New quest for this goal") { var d = QuestDraft(day: store.today); d.goalID = id; app.editor = .quest(d, nil) }
                Button(g.status == .archived ? "Restore" : "Archive") { app.attempt { try $0.setGoalArchived(id, g.status != .archived) } }
            } } }
            .confirmationDialog("Is this goal finished?", isPresented: $confirm, titleVisibility: .visible) { Button("Complete goal") { app.attempt { try $0.setGoalCompleted(id, true) } } } message: { Text(g.isMajor ? "You'll earn 2,000 XP once. You can undo this." : "You can undo this.") }
            .sheet(item: $stone) { s in MilestoneEditor(draft: s, goalID: id) }
        } else { ContentUnavailableView("This goal is gone", systemImage: "flag") }
    }
    private func hero(_ g: GoalItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text(g.category ?? "Goal"); Spacer(); if let t = g.target { Text("Due \(t.short)") } }.font(.subheadline.weight(.semibold))
            Text(g.title).font(.system(.largeTitle, weight: .heavy)).tracking(-0.8).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 10)
            if !g.number.isEmpty { VStack(alignment: .leading, spacing: 2) { Text(g.number).font(.system(size: 50, weight: .heavy, design: .rounded)).tracking(-2); Text(g.caption(shown: g.number)).font(.subheadline.weight(.semibold)) }; if let f = g.progress.fraction { Meter(value: f) } }
        }.padding(20).frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading).poster(g.color, art: CGSize(width: 420, height: 260), fade: .far)
    }
    @ViewBuilder private func chart(_ g: GoalItem) -> some View {
        if case .metric(let c, let s, let t, let u) = g.progress {
            VStack(alignment: .leading, spacing: 12) {
                Text(g.counts ? "Progress" : "How it has moved").font(.title3.bold())
                if g.counts { DotGrid(done: Int(c), total: Int(t), color: Palette.mark(g.color)) } else {
                    NumberChart(points: (try? store.metricHistory(g)) ?? [], target: t, end: g.target, color: Palette.mark(g.color))
                    HStack { Text("\(s.formatted()) on \(g.start.short)"); Spacer(); Text("Target \(t.formatted())\(g.target.map { ", \($0.short)" } ?? "")") }.font(.footnote).foregroundStyle(Palette.secondary)
                }
                if let n = pace(g, c, s, t) { Text(n).font(.subheadline) }
                if g.status == .active {
                    HStack { TextField("Current number", text: $metric, prompt: Text("Now \(c.formatted())")).textFieldStyle(.roundedBorder).controlSize(.large).frame(maxWidth: 160)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        if !u.isEmpty { Text(u) }
                        Button("Update") { if let v = try? Double(metric, format: .number) { app.attempt { try $0.setMetric(id, v) }; metric = "" } else { app.message = "Enter a number, like 3.7." } }.buttonStyle(.bordered).controlSize(.large).disabled(metric.isEmpty) }
                }
            }.panel()
        }
    }
    private func pace(_ g: GoalItem, _ c: Double, _ s: Double, _ t: Double) -> String? {
        guard g.status == .active else { return nil }; if g.progress.fraction == 1 { return "You reached your number." }
        guard let end = g.target, end >= store.today, end > g.start else { return nil }
        let weeks = Double(store.today.days(until: end)) / 7, left = t - c
        if g.counts, left > 0, weeks >= 1 { return weeks / left >= 1.5 ? "\(left.formatted()) to go. About one every \(Int((weeks / left).rounded())) weeks gets you there." : "\(left.formatted()) to go. About \(Int((left / weeks).rounded(.up))) a week gets you there." }
        let whole = Double(g.start.days(until: end)), gone = Double(g.start.days(until: store.today)), even = s + (t - s) * min(1, max(0, gone / whole))
        let places = [s, t, c].map(Self.decimals).max() ?? 0
        return "A steady pace would put you at \(even.formatted(.number.precision(.fractionLength(places)))) today."
    }
    private static func decimals(_ v: Double) -> Int { (0...4).first { let m = pow(10, Double($0)); return abs(v * m - (v * m).rounded()) < 1e-6 } ?? 4 }
    private func milestones(_ g: GoalItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text("Milestones").font(.title3.bold()); Spacer(); Button("Add", systemImage: "plus") { stone = StoneDraft() }.accessibilityIdentifier("add-milestone") }
            if g.milestones.isEmpty { Text("Break this into a few points you can recognize when you get there.").foregroundStyle(Palette.secondary) }
            ForEach(g.milestones) { m in let c = Palette.mark(g.color)
                HStack(alignment: .top, spacing: 8) {
                    Button { app.attempt { try $0.setMilestoneCompleted(m.id, !m.isDone) } } label: { ZStack { Circle().fill(m.isDone ? c : Palette.fill); Circle().strokeBorder(c, lineWidth: 2.5); if m.isDone { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(Palette.paper) } }.frame(width: 28, height: 28).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(PressStyle()).accessibilityLabel(m.isDone ? "Undo \(m.title)" : "Complete \(m.title)").padding(.leading, -8)
                    VStack(alignment: .leading, spacing: 2) { Text(m.title).strikethrough(m.isDone).foregroundStyle(m.isDone ? Palette.secondary : .primary); Text([m.criteria, m.target?.short ?? "", m.earnsXP ? "500 XP" : ""].filter { !$0.isEmpty }.joined(separator: ", ")).font(.subheadline).foregroundStyle(Palette.secondary) }.padding(.top, 10).padding(.bottom, 12)
                    Spacer()
                    Menu { Button("Edit") { stone = StoneDraft(existing: m.id, title: m.title, criteria: m.criteria, target: m.target, earnsXP: m.earnsXP) }; Button("Delete", role: .destructive) { app.attempt { try $0.deleteMilestone(m.id) } } } label: { Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44) }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Options for \(m.title)")
                }
                .background(alignment: .topLeading) { if m.id != g.milestones.last?.id { Rectangle().fill(m.isDone ? c : Palette.track).frame(width: 3).padding(.top, 36).padding(.bottom, -14).offset(x: 12.5) } }
            }
        }.panel()
    }
    private func work(_ g: GoalItem) -> some View {
        let w = (try? store.goalWork(g.id, weeks: 8)) ?? [], n = w.reduce(0, +), next = ((try? store.upcoming(g.id)) ?? []).prefix(4)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Work on this goal").font(.title3.bold())
            if n > 0 { WeekBars(values: w, color: Palette.mark(g.color)); Text("\(n) \(n == 1 ? "quest" : "quests") finished in the last 8 weeks").font(.subheadline).foregroundStyle(Palette.secondary) } else { Text("Quests you link to this goal show up here.").foregroundStyle(Palette.secondary) }
            if !next.isEmpty { Text("Coming up").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary).padding(.top, 6); ForEach(next) { q in HStack { Text(q.title); Spacer(); Text(q.day == store.today ? "Today" : q.day.short).font(.subheadline).foregroundStyle(Palette.secondary) }.frame(minHeight: 30) } }
            if g.status == .active { Button("Add a quest for this goal") { var d = QuestDraft(day: store.today); d.goalID = id; app.editor = .quest(d, nil) }.buttonStyle(.bordered).padding(.top, 4) }
        }.panel()
    }
}

struct MilestoneEditor: View {
    @State var draft: GoalDetail.StoneDraft
    let goalID: UUID
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $draft.title, prompt: Text("What will you reach?")).accessibilityIdentifier("milestone-title")
                TextField("Done when", text: $draft.criteria, prompt: Text("How will you know it's done?"), axis: .vertical)
                Toggle("Set a date", isOn: .init { draft.target != nil } set: { draft.target = $0 ? store.today.adding(days: 30) : nil })
                if let t = draft.target { DatePicker("Date", selection: Binding { t } set: { draft.target = $0 }.date, displayedComponents: .date) }
                SwiftUI.Section { Toggle("Big enough to earn 500 XP", isOn: $draft.earnsXP) } footer: { Text("Use this for something that takes about a month.") }
            }.formStyle(.grouped).toggleStyle(SwitchToggleStyle(tint: Palette.block("green"))).navigationTitle(draft.existing == nil ? "New milestone" : "Edit milestone").toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { if app.attempt({ try $0.saveMilestone(goalID: goalID, id: draft.existing, title: draft.title, criteria: draft.criteria, target: draft.target, earnsXP: draft.earnsXP) }) { dismiss() } }.disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
        }
        #if os(macOS)
        .frame(width: 440, height: 400)
        #endif
    }
}

struct GoalEditor: View {
    @State var draft: GoalDraft
    let goalID: UUID?
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $draft.title, prompt: Text("What do you want to achieve?")).font(.title3).accessibilityIdentifier("goal-title")
                Picker("Category", selection: $draft.categoryID) { Text("None").tag(UUID?.none); ForEach((try? store.categories()) ?? []) { Text($0.name).tag(UUID?.some($0.id)) } }
                SwiftUI.Section {
                    DatePicker("Starts", selection: $draft.start.date, displayedComponents: .date)
                    Toggle("Set a target date", isOn: .init { draft.target != nil } set: { draft.target = $0 ? max(draft.start, Day(year: store.today.year, month: 12, day: 31)!) : nil })
                    if let t = draft.target { DatePicker("Target date", selection: Binding { t } set: { draft.target = $0 }.date, displayedComponents: .date) }
                }
                SwiftUI.Section {
                    Toggle("Track a number", isOn: .init { draft.metricTarget != nil } set: { draft.metricTarget = $0 ? 10 : nil; draft.metricStart = $0 ? 0 : nil; draft.metricCurrent = $0 ? 0 : nil })
                    if draft.metricTarget != nil {
                        TextField("Starting from", value: $draft.metricStart, format: .number); TextField("Now", value: $draft.metricCurrent, format: .number); TextField("Target", value: $draft.metricTarget, format: .number)
                        TextField("Unit", text: $draft.unit, prompt: Text("badges, pages, GPA"))
                    }
                } footer: { Text("Skip this if the goal doesn't have a number. Milestones can show progress instead.") }
                SwiftUI.Section { Toggle("Major yearly goal", isOn: $draft.isMajor); TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(3...8) } footer: { Text("A major yearly goal earns 2,000 XP when you complete it.") }
            }.formStyle(.grouped).toggleStyle(SwitchToggleStyle(tint: Palette.block("green"))).navigationTitle(goalID == nil ? "New goal" : "Edit goal").toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { if app.attempt({ try $0.saveGoal(draft, id: goalID) }) { dismiss() } }.disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("goal-save") }
            }
        }
        #if os(macOS)
        .frame(width: 480, height: 580)
        #endif
    }
}
