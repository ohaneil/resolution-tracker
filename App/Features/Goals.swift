import ResolveData
import ResolveDomain
import SwiftUI

struct GoalsView: View {
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @State private var filter = ItemStatus.active
    var body: some View {
        let _ = store.revision
        let goals = ((try? store.goals()) ?? []).filter { $0.status == filter }
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack { Text("Goals").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader); Spacer(); Button("New goal") { app.newGoal() }.buttonStyle(.bordered).accessibilityIdentifier("new-goal") }
                Picker("Show", selection: $filter) { Text("Active").tag(ItemStatus.active); Text("Completed").tag(ItemStatus.completed); Text("Archived").tag(ItemStatus.archived) }.pickerStyle(.segmented).labelsHidden()
                if goals.isEmpty { Text(filter == .active ? "No active goals. Add one when you know what you want this year to be about." : filter == .completed ? "Goals you finish will be kept here." : "Archived goals keep their history here.").foregroundStyle(Palette.secondary) }
                ForEach(goals) { g in
                    NavigationLink { GoalDetail(id: g.id) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(g.title).font(.title2.weight(.semibold)).multilineTextAlignment(.leading)
                            Text(g.evidence).font(.subheadline).foregroundStyle(Palette.secondary)
                            if let f = g.progress.fraction { ProgressLine(value: f).padding(.top, 5) }
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                    }.buttonStyle(.plain)
                }
            }.padding(20).frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Palette.paper).navigationTitle("").toolbarTitleDisplayMode(.inline)
    }
}
extension GoalItem {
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
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(g.title).font(.largeTitle.bold()); Text([g.category, g.evidence].compactMap(\.self).joined(separator: ". ")).foregroundStyle(Palette.secondary)
                        if let f = g.progress.fraction { ProgressLine(value: f, height: 6).padding(.top, 6) }
                        if !g.notes.isEmpty { Text(g.notes).padding(.top, 6) }
                    }
                    if case .metric(let c, _, _, let u) = g.progress, g.status == .active {
                        HStack { TextField("Current number", text: $metric, prompt: Text(c.formatted())).textFieldStyle(.roundedBorder).frame(maxWidth: 140)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            if !u.isEmpty { Text(u) }
                            Button("Update") { if let v = try? Double(metric, format: .number) { app.attempt { try $0.setMetric(id, v) }; metric = "" } else { app.message = "Enter a number, like 3.7." } }.buttonStyle(.bordered).disabled(metric.isEmpty) }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack { Text("Milestones").font(.title3.bold()); Spacer(); Button("Add", systemImage: "plus") { stone = StoneDraft() }.accessibilityIdentifier("add-milestone") }
                        if g.milestones.isEmpty { Text("Break this into a few points you can recognize when you get there.").foregroundStyle(Palette.secondary) }
                        ForEach(g.milestones) { m in
                            HStack(alignment: .top, spacing: 8) {
                                Button { app.attempt { try $0.setMilestoneCompleted(m.id, !m.isDone) } } label: { Image(systemName: m.isDone ? "checkmark.circle.fill" : "circle").font(.title2).frame(minWidth: 44, minHeight: 44) }.buttonStyle(.plain).accessibilityLabel(m.isDone ? "Undo \(m.title)" : "Complete \(m.title)").padding(.leading, -10)
                                VStack(alignment: .leading, spacing: 2) { Text(m.title).strikethrough(m.isDone).foregroundStyle(m.isDone ? Palette.secondary : .primary); Text([m.criteria, m.target?.short ?? "", m.earnsXP ? "500 XP" : ""].filter { !$0.isEmpty }.joined(separator: ", ")).font(.subheadline).foregroundStyle(Palette.secondary) }.padding(.top, 10)
                                Spacer()
                                Menu { Button("Edit") { stone = StoneDraft(existing: m.id, title: m.title, criteria: m.criteria, target: m.target, earnsXP: m.earnsXP) }; Button("Delete", role: .destructive) { app.attempt { try $0.deleteMilestone(m.id) } } } label: { Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44) }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Options for \(m.title)")
                            }
                        }
                    }
                    Button { if g.status == .completed { app.attempt { try $0.setGoalCompleted(id, false) } } else { confirm = true } } label: { Text(g.status == .completed ? "Mark as not finished" : g.progress.fraction == 1 ? "You got there. Complete this goal" : "Complete goal").frame(maxWidth: .infinity, minHeight: 28) }
                        .buttonStyle(.borderedProminent).tint(.primary).foregroundStyle(Palette.paper).disabled(g.status == .archived)
                }.padding(20).frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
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
