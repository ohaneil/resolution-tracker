import ResolveData
import ResolveDomain
import SwiftData
import SwiftUI
import os

@main struct ResolveApp: App {
    @State private var app = AppModel()
    var body: some Scene {
        WindowGroup {
            Group {
                if let store = app.store { RootView().environment(store).id(app.isDemo) }
                else { StorageProblemView() }
            }
            .environment(app)
            .preferredColorScheme(app.appearance.scheme)
            #if os(macOS)
            .frame(minWidth: 860, minHeight: 560)
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 1_180, height: 760)
        .commands { AppCommands(app: app) }
        #endif
        #if os(macOS)
        Settings { if let store = app.store { NavigationStack { SettingsView() }.environment(store).environment(app).frame(width: 540, height: 620) } }
        #endif
    }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: Self { self }
    var scheme: ColorScheme? { switch self { case .system: nil; case .light: .light; case .dark: .dark } }
}

enum Section: String, CaseIterable, Identifiable {
    case today = "Today", calendar = "Calendar", goals = "Goals", rank = "Rank", insights = "Insights", reflection = "Reflection"
    var id: Self { self }
    var icon: String {
        switch self { case .today: "checkmark.circle"; case .calendar: "calendar"; case .goals: "flag"; case .rank: "shield"; case .insights: "chart.xyaxis.line"; case .reflection: "book.closed" }
    }
}

/// What the "new" sheet is creating or editing.
enum Editor: Identifiable {
    case quest(QuestDraft, UUID?), goal(GoalDraft, UUID?)
    var id: String { switch self { case .quest(_, let i): "q\(i?.uuidString ?? "new")"; case .goal(_, let i): "g\(i?.uuidString ?? "new")" } }
}

@MainActor @Observable final class AppModel {
    private(set) var store: ResolveStore?
    private(set) var isDemo = false
    var section = Section.today
    var editor: Editor?
    var selectedQuest: String?
    var message: String?
    var showReminderPrompt = false
    var appearance: Appearance { didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "appearance") } }
    var haptics: Bool { didSet { UserDefaults.standard.set(haptics, forKey: "haptics") } }
    private static let log = Logger(subsystem: "app.resolve.personal", category: "storage")

    init() {
        appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system
        haptics = UserDefaults.standard.object(forKey: "haptics") as? Bool ?? false
        open(demo: UserDefaults.standard.bool(forKey: "demo"))
    }

    static func folder() throws -> URL {
        var f = URL.applicationSupportDirectory.appending(path: "Resolve", directoryHint: .isDirectory)
        #if DEBUG
        if let name = UserDefaults.standard.string(forKey: "testStore") { f = URL.temporaryDirectory.appending(path: name, directoryHint: .isDirectory) }
        #endif
        try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); return f
    }
    private func open(demo: Bool) {
        do {
            let s = try ResolveStore(container: ResolveStore.container(url: Self.folder().appending(path: demo ? "demo.store" : "resolve.store")))
            if demo, try s.goals().isEmpty { try s.loadDemo() }
            store = s; isDemo = demo; selectedQuest = nil; refresh()
        } catch { store = nil; Self.log.error("Could not open storage: \(error.localizedDescription, privacy: .private)") }
    }
    func retry() { open(demo: false) }
    func setDemo(_ on: Bool) { UserDefaults.standard.set(on, forKey: "demo"); open(demo: on); section = .today }
    func resetDemo() { guard isDemo else { return }; attempt { try $0.loadDemo() } }

    /// Fills in scheduled quests around today and refreshes notifications. Runs at launch and when the day changes.
    func refresh() {
        attempt { s in try s.generate(from: s.today.adding(days: -60), through: s.today.adding(days: 42)) }
    }
    /// Runs a change and shows a plain message if it can't be made.
    @discardableResult func attempt(_ body: (ResolveStore) throws -> Void) -> Bool {
        guard let store else { return false }
        do { try body(store); if !isDemo { Notifier.sync(store) }; return true } catch { message = error.localizedDescription; return false }
    }
    func toggle(_ q: QuestItem) { attempt { q.status == .pending ? try $0.complete(q.id) : try $0.undo(q.id) } }
    func newQuest(on day: Day? = nil) { guard let store else { return }; editor = .quest(QuestDraft(day: day ?? store.today), nil) }
    func newGoal() { guard let store else { return }; editor = .goal(GoalDraft(start: store.today), nil) }
    func edit(_ q: QuestItem) { attempt { if let d = try $0.questDraft(q) { editor = .quest(d, q.questID) } } }

    /// Saves a copy of the current data before anything replaces it.
    func safetyCopy() throws {
        guard let store else { return }
        let dir = try Self.folder().appending(path: "Backups", directoryHint: .isDirectory); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeSeparator(.omitted))
        try store.backup().encoded().write(to: dir.appending(path: "before-import-\(stamp).json"), options: .atomic)
    }
}

struct StorageProblemView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        ContentUnavailableView {
            Label("Your data couldn't be opened", systemImage: "externaldrive.badge.exclamationmark")
        } description: { Text("Nothing has been deleted. Try again, and if it keeps happening, restart your device before reinstalling.") }
        actions: { Button("Try again") { app.retry() }.buttonStyle(.borderedProminent) }
    }
}

#if os(macOS)
struct AppCommands: Commands {
    let app: AppModel
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Quest") { app.newQuest() }.keyboardShortcut("n")
            Button("New Goal") { app.newGoal() }.keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandMenu("Go") {
            ForEach(Array(Section.allCases.enumerated()), id: \.element) { i, s in Button(s.rawValue) { app.section = s }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)"))) }
        }
    }
}
#endif
