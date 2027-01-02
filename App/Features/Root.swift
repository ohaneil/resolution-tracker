import ResolveData
import ResolveDomain
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @Environment(\.scenePhase) private var phase
    var body: some View {
        @Bindable var app = app
        @Bindable var store = store
        layout
            .tint(.primary)
            .sheet(item: $app.editor) { e in
                switch e { case .quest(let d, let id): QuestEditor(draft: d, questID: id); case .goal(let d, let id): GoalEditor(draft: d, goalID: id) }
            }
            .sheet(isPresented: .init { store.rankUp != nil } set: { if !$0 { store.rankUp = nil } }) { if let r = store.rankUp { RankUpView(rank: r) { store.rankUp = nil } } }
            .alert("That didn't work", isPresented: .init { app.message != nil } set: { if !$0 { app.message = nil } }) { Button("OK") {} } message: { Text(app.message ?? "") }
            .onChange(of: phase) { _, p in if p == .active { app.refresh() } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in app.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in app.refresh() }
    }

    @ViewBuilder private var layout: some View {
        let _ = store.revision
        if (try? store.profile.onboarded) == false { OnboardingView() } else { main }
    }

    #if os(macOS)
    private var main: some View {
        @Bindable var app = app
        return NavigationSplitView {
            List(Section.allCases, selection: .init { Optional(app.section) } set: { if let s = $0 { app.section = s } }) { s in Label(s.rawValue, systemImage: s.icon).tag(s) }
                .navigationSplitViewColumnWidth(min: 190, ideal: 212)
                .safeAreaInset(edge: .bottom) { VStack(spacing: 10) { if app.isDemo { DemoBanner() }; RankLine() }.padding(14) }
        } detail: {
            NavigationStack { screen(app.section) }
                .toolbar { ToolbarItem(placement: .primaryAction) { Menu { Button("New quest") { app.newQuest() }; Button("New goal") { app.newGoal() } } label: { Label("New quest", systemImage: "plus") } primaryAction: { app.newQuest() } } }
                .inspector(isPresented: .init { app.selectedQuest != nil && [.today, .calendar].contains(app.section) } set: { if !$0 { app.selectedQuest = nil } }) {
                    if let id = app.selectedQuest { QuestDetail(id: id).inspectorColumnWidth(min: 260, ideal: 310, max: 400) }
                }
        }
    }
    #else
    private enum Tabs: Hashable { case today, goals, calendar, rank, add }
    @State private var tab = Tabs.today
    private var main: some View {
        @Bindable var app = app
        return TabView(selection: .init { tab } set: { if $0 == .add { app.newQuest() } else { tab = $0 } }) {
            Tab("Today", systemImage: Section.today.icon, value: Tabs.today) { stack(.today) }
            Tab("Goals", systemImage: Section.goals.icon, value: Tabs.goals) { stack(.goals) }
            Tab("Calendar", systemImage: Section.calendar.icon, value: Tabs.calendar) { stack(.calendar) }
            Tab("Rank", systemImage: Section.rank.icon, value: Tabs.rank) { stack(.rank) }
            Tab("New quest", systemImage: "plus", value: Tabs.add, role: .search) { Color.clear }
        }
        .sheet(isPresented: .init { app.selectedQuest != nil } set: { if !$0 { app.selectedQuest = nil } }) { if let id = app.selectedQuest { NavigationStack { QuestDetail(id: id) }.presentationDetents([.medium, .large]) } }
    }
    private func stack(_ s: Section) -> some View {
        NavigationStack {
            screen(s).safeAreaInset(edge: .top, spacing: 0) { if app.isDemo { DemoBanner().padding(.horizontal, 20).padding(.bottom, 6) } }
                .toolbar { if s == .today { ToolbarItem(placement: .topBarTrailing) { Menu {
                    NavigationLink { ReflectionView() } label: { Label("Reflection", systemImage: Section.reflection.icon) }
                    NavigationLink { InsightsView() } label: { Label("Insights", systemImage: Section.insights.icon) }
                    NavigationLink { SettingsView() } label: { Label("Settings", systemImage: "gearshape") }
                } label: { Label("More", systemImage: "ellipsis") } } } }
        }
    }
    #endif

    @ViewBuilder private func screen(_ s: Section) -> some View {
        switch s { case .today: TodayView(); case .calendar: CalendarView(); case .goals: GoalsView(); case .rank: RankView(); case .insights: InsightsView(); case .reflection: ReflectionView() }
    }
}

struct DemoBanner: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        HStack { Text("Sample data").fontWeight(.semibold); Spacer(); Button { app.setDemo(false) } label: { Text("Use my own").underline().frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain) }
            .font(.footnote).padding(.horizontal, 12).background(Palette.fill, in: .rect(cornerRadius: 10))
    }
}

struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @State private var chosen: Set<String> = []
    @State private var goal = ""
    @State private var action = ""
    private let options = [("School", "blue"), ("Robotics", "orange"), ("Scouting", "green"), ("Building things", "plum"), ("Gaming", "teal"), ("Routine", "gray")]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Set up your year").font(.largeTitle.bold())
                    Text("Choose what matters, break it into small quests, and check them off. Finishing planned work earns XP and raises your rank. Days off never cost you anything.").foregroundStyle(Palette.secondary)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("What are you working on?").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                        ForEach(options, id: \.0) { o in let on = chosen.contains(o.0)
                            Button { if on { chosen.remove(o.0) } else { chosen.insert(o.0) } } label: {
                                HStack { Text(o.0); Spacer(); if on { Image(systemName: "checkmark") } }.fontWeight(.semibold).padding(.horizontal, 16).frame(minHeight: 60)
                                    .frame(maxHeight: .infinity).modifier(Choice(color: o.1, on: on))
                            }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Your first goal, if you have one").font(.headline)
                    TextField("Goal", text: $goal, prompt: Text("Something you want done this year")).modifier(FieldBox()).accessibilityIdentifier("onboarding-goal")
                    TextField("First quest", text: $action, prompt: Text("One small thing you can do today")).modifier(FieldBox()).accessibilityIdentifier("onboarding-quest")
                }
                Text("Everything stays on this device. There's no account, and nothing is sent anywhere.").font(.footnote).foregroundStyle(Palette.secondary)
                VStack(spacing: 12) {
                    Button { finish() } label: { Text("Start").frame(maxWidth: .infinity, minHeight: 32) }.buttonStyle(.borderedProminent).tint(.primary).foregroundStyle(Palette.paper).keyboardShortcut(.defaultAction).accessibilityIdentifier("onboarding-start")
                    Button("Look around with sample data") { app.setDemo(true) }.buttonStyle(.plain).frame(minHeight: 44)
                }.controlSize(.large)
            }.padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
    }
    private func finish() {
        app.attempt { s in
            for o in options where chosen.contains(o.0) { try s.saveCategory(name: o.0, color: o.1) }
            let blank = { (t: String) in t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }, category = chosen.count == 1 ? try s.categories().first?.id : nil
            var goalID: UUID?
            if !blank(goal) { var d = GoalDraft(start: s.today); d.title = goal; d.categoryID = category; goalID = try s.saveGoal(d) }
            if !blank(action) { var d = QuestDraft(day: s.today); d.title = action; d.isPriority = true; d.goalID = goalID; d.categoryID = category; try s.saveQuest(d) }
            try s.finishOnboarding()
        }
    }
}

private struct Choice: ViewModifier {
    let color: String, on: Bool
    func body(content: Content) -> some View { if on { content.poster(color, radius: 18, art: CGSize(width: 180, height: 90)) } else { content.background(Palette.mark(color).opacity(0.15), in: .rect(cornerRadius: 18)) } }
}
private struct FieldBox: ViewModifier {
    func body(content: Content) -> some View { content.textFieldStyle(.plain).padding(.horizontal, 14).frame(minHeight: 48).background(Palette.fill, in: .rect(cornerRadius: 12)) }
}
