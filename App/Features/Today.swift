import ResolveData
import ResolveDomain
import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    var body: some View {
        let _ = store.revision
        let t = store.today, items = (try? store.items(from: t, through: t)) ?? [], late = (try? store.carriedOver()) ?? [], rest = (try? store.isRest(t)) ?? false
        let pri = items.filter(\.isPriority), daily = items.filter { !$0.isPriority && $0.recurrence != nil }, other = items.filter { !$0.isPriority && $0.recurrence == nil }
        List {
            VStack(alignment: .leading, spacing: 4) {
                Text(t.weekdayName).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("\(t.monthDay). \(summary(items, pri, rest))").foregroundStyle(Palette.secondary).accessibilityIdentifier("today-summary")
            }.padding(.bottom, 10).plainRow()
            if items.isEmpty && late.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(rest ? "Nothing planned. Enjoy it." : "Pick one thing that would make today count.").font(.title3)
                    Button("Add a quest") { app.newQuest() }.buttonStyle(.bordered).controlSize(.large)
                }.padding(.vertical, 20).plainRow()
            }
            ForEach(pri) { QuestRow(quest: $0, big: true).plainRow() }
            group("Every day", daily); group("Also today", other); group("From earlier days", late, dated: true)
            Button { app.attempt { try $0.setRest(t, !rest) } } label: { Label(rest ? "Plan today as a normal day" : "Make today a rest day", systemImage: rest ? "sun.max" : "moon") }
                .buttonStyle(.plain).font(.subheadline).foregroundStyle(Palette.secondary).frame(minHeight: 44).padding(.top, 8).plainRow()
        }
        .listStyle(.plain).scrollContentBackground(.hidden).background(Palette.paper)
        #if os(iOS)
        .safeAreaInset(edge: .bottom) { RankLine().padding(.horizontal, 20).padding(.vertical, 10).background(Palette.paper) }
        #endif
        .navigationTitle("").toolbarTitleDisplayMode(.inline)
    }
    @ViewBuilder private func group(_ title: String, _ items: [QuestItem], dated: Bool = false) -> some View {
        if !items.isEmpty {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary).padding(.top, 16).accessibilityAddTraits(.isHeader).plainRow()
            ForEach(items) { QuestRow(quest: $0, dated: dated).plainRow() }
        }
    }
    private func summary(_ all: [QuestItem], _ pri: [QuestItem], _ rest: Bool) -> String {
        let active = all.filter { $0.status != .skipped }, plan = pri.filter { $0.status != .skipped }, left = plan.filter { !$0.isDone }.count
        if !active.isEmpty, active.allSatisfy(\.isDone) { return "Everything you planned is done." }
        if rest { return "Rest day. Anything here is optional." }
        if all.isEmpty { return "Nothing planned yet." }
        if plan.isEmpty { return "\(active.filter(\.isDone).count) of \(active.count) done." }
        return left == 0 ? "Priorities done, 50 XP bonus added." : "\(left) \(left == 1 ? "priority" : "priorities") left for the 50 XP bonus."
    }
}

struct QuestRow: View {
    let quest: QuestItem
    var big = false, dated = false
    @Environment(AppModel.self) private var app
    var body: some View {
        HStack(alignment: big ? .top : .center, spacing: 6) {
            CheckButton(quest: quest).padding(.leading, -8).padding(.top, big ? 1 : 0)
            Button { app.selectedQuest = quest.id } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(quest.title).font(big ? .title2.weight(.semibold) : .body).strikethrough(quest.isDone).foregroundStyle(quest.status == .pending ? .primary : Palette.secondary).multilineTextAlignment(.leading)
                    if let d = detail { Text(d).font(.subheadline).foregroundStyle(Palette.secondary) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, big ? 10 : 6).contentShape(.rect)
            }.buttonStyle(.plain)
        }
        .questActions(quest)
    }
    private var detail: String? {
        let d = dated ? [quest.day.short, quest.category].compactMap(\.self).joined(separator: ", ") : big ? quest.detail : ""
        let s = [d, quest.status == .skipped ? "Skipped" : ""].filter { !$0.isEmpty }.joined(separator: ", "); return s.isEmpty ? nil : s
    }
}

private struct QuestActions: ViewModifier {
    let quest: QuestItem
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    func body(content: Content) -> some View {
        content
            .contextMenu { menu }
            .swipeActions(edge: .trailing) {
                if quest.status == .pending {
                    Button("Tomorrow") { app.attempt { try $0.reschedule(quest.id, to: store.today.adding(days: 1)) } }.tint(Palette.block("blue"))
                    Button("Skip") { app.attempt { try $0.skip(quest.id) } }.tint(Palette.block("gray"))
                }
            }
    }
    @ViewBuilder private var menu: some View {
        Button("Edit") { app.edit(quest) }
        if quest.status == .pending {
            if quest.day != store.today { Button("Move to today") { app.attempt { try $0.reschedule(quest.id, to: store.today) } } }
            Button("Move to tomorrow") { app.attempt { try $0.reschedule(quest.id, to: store.today.adding(days: 1)) } }
            Button("Skip") { app.attempt { try $0.skip(quest.id) } }
            Button(quest.isPriority ? "Remove from priorities" : "Make a priority") { app.attempt { try $0.setPriority(quest.id, !quest.isPriority) } }
        } else { Button("Undo") { app.toggle(quest) } }
    }
}
extension View { func questActions(_ q: QuestItem) -> some View { modifier(QuestActions(quest: q)) } }

struct QuestDetail: View {
    let id: String
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var moving = false
    @State private var moveTo = Date.now
    @State private var confirmStop = false
    var body: some View {
        let _ = store.revision
        if let q = try? store.item(id) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(q.title).font(.title2.bold())
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 10) {
                        row("When", [q.day.text(.dateTime.weekday(.wide).month().day()), q.minute.map(clock), q.duration.map { "\($0) min" }].compactMap(\.self).joined(separator: ", "))
                        if q.wasMoved { row("Moved", "From \(q.originalDay.short)") }
                        row("Size", "\(q.difficulty.label), \(q.xp) XP"); row("Repeats", q.recurrence?.text ?? "Never")
                        if let c = q.category { row("Category", c) }; if let g = q.goal { row("Goal", g) }; if let m = q.milestone { row("Milestone", m) }
                    }
                    if !q.notes.isEmpty { VStack(alignment: .leading, spacing: 6) { Text("Notes").font(.headline); Text(q.notes).foregroundStyle(Palette.secondary).textSelection(.enabled) } }
                    VStack(spacing: 10) {
                        if q.status != .pending || q.day <= store.today { Button { app.toggle(q) } label: { Text(q.status == .pending ? "Complete" : "Undo").frame(maxWidth: .infinity, minHeight: 28) }.buttonStyle(.borderedProminent).tint(.primary).foregroundStyle(Palette.paper) }
                        if q.status == .pending { HStack {
                            Button { moveTo = q.day.noon; moving = true } label: { Text("Reschedule").frame(maxWidth: .infinity, minHeight: 28) }
                                .popover(isPresented: $moving) { VStack { DatePicker("New date", selection: $moveTo, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
                                    Button("Move") { app.attempt { try $0.reschedule(id, to: Day(moveTo, in: .autoupdatingCurrent)) }; moving = false }.buttonStyle(.borderedProminent).tint(.primary).foregroundStyle(Palette.paper) }.padding().frame(minWidth: 300).presentationCompactAdaptation(.popover) }
                            Button { app.attempt { try $0.skip(id) } } label: { Text("Skip").frame(maxWidth: .infinity, minHeight: 28) }
                        }.buttonStyle(.bordered) }
                    }
                    let past = ((try? store.history(of: q.questID)) ?? []).filter { $0.id != id }.prefix(8)
                    if !past.isEmpty { VStack(alignment: .leading, spacing: 8) { Text("History").font(.headline); ForEach(past) { h in HStack { Text(h.day.text(.dateTime.weekday().month().day())); Spacer(); Text(h.isDone ? "Done" : "Skipped").foregroundStyle(Palette.secondary) }.font(.subheadline) } } }
                    HStack { Button("Edit") { dismiss(); app.selectedQuest = nil; app.edit(q) }; Spacer(); Button("Stop this quest", role: .destructive) { confirmStop = true } }.buttonStyle(.borderless)
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
            .confirmationDialog("Stop \"\(q.title)\"?", isPresented: $confirmStop, titleVisibility: .visible) { Button("Stop quest", role: .destructive) { app.attempt { try $0.archiveQuest(q.questID) }; app.selectedQuest = nil } } message: { Text("Anything still planned is removed. What you finished, and its XP, stays.") }
            #if os(iOS)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { app.selectedQuest = nil } } }
            #endif
        } else { ContentUnavailableView("Nothing selected", systemImage: "checkmark.circle") }
    }
    private func row(_ k: String, _ v: String) -> some View { GridRow { Text(k).foregroundStyle(Palette.secondary); Text(v) }.accessibilityElement(children: .combine) }
}

struct QuestEditor: View {
    @State var draft: QuestDraft
    let questID: UUID?
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private enum Repeat: String, CaseIterable { case never = "Never", daily = "Every day", weekly = "Certain days", monthly = "Monthly" }
    var body: some View {
        let goals = ((try? store.goals()) ?? []).filter { $0.status == .active || $0.id == draft.goalID }, cats = (try? store.categories()) ?? []
        NavigationStack {
            Form {
                TextField("Title", text: $draft.title, prompt: Text("What will you do?")).font(.title3).accessibilityIdentifier("quest-title")
                SwiftUI.Section {
                    Picker("Size", selection: $draft.difficulty) { ForEach(Difficulty.allCases, id: \.self) { Text("\($0.label), \(store.rewards.xp(for: $0.awardKind)) XP").tag($0) } }
                    Toggle("Priority", isOn: $draft.isPriority)
                } footer: { Text("Finish every priority planned for a day to earn a 50 XP bonus.") }
                SwiftUI.Section {
                    DatePicker(draft.recurrence == nil ? "Date" : "Starts", selection: $draft.day.date, displayedComponents: .date)
                    Toggle("Set a time", isOn: .init { draft.startMinute != nil } set: { draft.startMinute = $0 ? 16 * 60 : nil })
                    if draft.startMinute != nil {
                        DatePicker("Time", selection: Binding { draft.startMinute ?? 0 } set: { draft.startMinute = $0 }.time, displayedComponents: .hourAndMinute)
                        Picker("Length", selection: $draft.durationMinutes) { Text("Not set").tag(Int?.none); ForEach([15, 30, 45, 60, 90, 120, 180], id: \.self) { Text("\($0) min").tag(Int?.some($0)) } }
                    }
                    Picker("Repeats", selection: repeats) { ForEach(Repeat.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    if case .weekly(let days) = draft.recurrence { WeekdayPicker(days: .init { days } set: { if !$0.isEmpty { draft.recurrence = .weekly($0) } }) }
                    if case .monthly(let d) = draft.recurrence { Stepper("Day \(d)", value: .init { d } set: { draft.recurrence = .monthly($0) }, in: 1...31) }
                    if draft.recurrence != nil {
                        Toggle("Set an end date", isOn: .init { draft.endDay != nil } set: { draft.endDay = $0 ? draft.day.adding(days: 90) : nil })
                        if let e = draft.endDay { DatePicker("Ends", selection: Binding { e } set: { draft.endDay = $0 }.date, displayedComponents: .date) }
                    }
                }
                SwiftUI.Section {
                    Picker("Goal", selection: $draft.goalID) { Text("None").tag(UUID?.none); ForEach(goals) { Text($0.title).tag(UUID?.some($0.id)) } }.onChange(of: draft.goalID) { draft.milestoneID = nil }
                    if let g = goals.first(where: { $0.id == draft.goalID }), !g.milestones.isEmpty { Picker("Milestone", selection: $draft.milestoneID) { Text("None").tag(UUID?.none); ForEach(g.milestones) { Text($0.title).tag(UUID?.some($0.id)) } } }
                    Picker("Category", selection: $draft.categoryID) { Text(draft.goalID == nil ? "None" : "Same as goal").tag(UUID?.none); ForEach(cats) { Text($0.name).tag(UUID?.some($0.id)) } }
                    TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(3...8)
                }
            }
            .formStyle(.grouped).toggleStyle(SwitchToggleStyle(tint: Palette.block("green"))).navigationTitle(questID == nil ? "New quest" : "Edit quest").toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { if app.attempt({ try $0.saveQuest(draft, id: questID); try $0.generate(from: $0.today.adding(days: -60), through: $0.today.adding(days: 42)) }) { dismiss() } }.disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("quest-save") }
            }
        }
        #if os(macOS)
        .frame(width: 480, height: 600)
        #endif
    }
    private var repeats: Binding<Repeat> {
        .init { switch draft.recurrence { case nil: .never; case .daily: .daily; case .weekly: .weekly; case .monthly: .monthly } }
        set: { switch $0 { case .never: draft.recurrence = nil; case .daily: draft.recurrence = .daily; case .weekly: draft.recurrence = .weekly([draft.day.weekday]); case .monthly: draft.recurrence = .monthly(draft.day.dayOfMonth) } }
    }
}

struct WeekdayPicker: View {
    @Binding var days: Set<Int>
    var body: some View {
        HStack(spacing: 4) {
            ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in let on = days.contains(d)
                Button { if on { days.remove(d) } else { days.insert(d) } } label: { Text(Calendar.current.veryShortWeekdaySymbols[d - 1]).fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 40).foregroundStyle(on ? Palette.paper : .primary).background(on ? Color.primary : Palette.fill, in: .rect(cornerRadius: 10)) }
                    .buttonStyle(.plain).accessibilityLabel(Calendar.current.weekdaySymbols[d - 1]).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
