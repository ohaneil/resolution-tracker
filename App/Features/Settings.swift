import ResolveData
import ResolveDomain
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// Files are written off the main thread.
nonisolated struct BackupFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    @State private var exporting = false
    @State private var importing = false
    @State private var file: BackupFile?
    @State private var incoming: Data?
    @State private var summary = ""
    @State private var confirmErase = false
    @State private var denied = false
    @State private var newCategory = ""
    var body: some View {
        let _ = store.revision
        @Bindable var app = app
        let p = try? store.profile, reminders = ((try? store.all(Reminder.self)) ?? []).filter { !$0.isDeleted }.sorted { $0.id.uuidString < $1.id.uuidString }
        Form {
            SwiftUI.Section("Look and feel") {
                Picker("Appearance", selection: $app.appearance) { ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) } }
                #if os(iOS)
                Toggle("Tap feedback", isOn: $app.haptics)
                #endif
                Text("Motion follows your device's Reduce Motion setting. Resolve makes no sounds.").font(.footnote).foregroundStyle(Palette.secondary)
            }
            SwiftUI.Section {
                if app.isDemo { Text("Reminders are off while you're looking at sample data.").foregroundStyle(Palette.secondary) } else {
                    if denied { Text("Notifications are turned off for Resolve. You can allow them in your device's settings. Everything else works without them.").font(.footnote).foregroundStyle(Palette.secondary) }
                    ForEach(reminders) { r in ReminderRow(reminder: r) { Task { denied = !(await Notifier.allow()); app.attempt { try $0.saveReminder(r) } } } }
                }
            } header: { Text("Reminders") } footer: { Text("No reminders are sent during quiet hours or on rest days. Open Resolve at least every couple of weeks so new ones can be scheduled.") }
            if let p {
                SwiftUI.Section("Quiet hours") {
                    DatePicker("From", selection: Binding { p.quietStart } set: { v in app.attempt { try $0.updateProfile { $0.quietStart = v } } }.time, displayedComponents: .hourAndMinute)
                    DatePicker("Until", selection: Binding { p.quietEnd } set: { v in app.attempt { try $0.updateProfile { $0.quietEnd = v } } }.time, displayedComponents: .hourAndMinute)
                }
                SwiftUI.Section { WeekdayPicker(days: .init { Set(p.restWeekdays) } set: { v in app.attempt { try $0.updateProfile { $0.restWeekdays = v.sorted() } } }) } header: { Text("Usual rest days") } footer: { Text("Rest days never lower your rank or your consistency. Times follow your device's time zone, now \(TimeZone.autoupdatingCurrent.identifier.replacingOccurrences(of: "_", with: " ")).") }
            }
            SwiftUI.Section("Categories") {
                ForEach((try? store.categories()) ?? []) { c in
                    HStack { Circle().fill(Palette.mark(c.color)).frame(width: 14, height: 14).accessibilityHidden(true); Text(c.name); Spacer()
                        Menu("Options for \(c.name)", systemImage: "ellipsis") { ForEach(Palette.names, id: \.self) { n in Button(n.capitalized) { app.attempt { try $0.saveCategory(id: c.id, name: c.name, color: n) } } }; Divider(); Button("Archive", role: .destructive) { app.attempt { try $0.archiveCategory(c.id) } } }.labelStyle(.iconOnly).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize() }
                }
                HStack { TextField("New category", text: $newCategory); Button("Add") { let n = ((try? store.categories()) ?? []).count; if app.attempt({ try $0.saveCategory(name: newCategory, color: Palette.names[n % Palette.names.count]) }) { newCategory = "" } }.disabled(newCategory.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            SwiftUI.Section {
                LabeledContent("Saved on", value: "This device only")
                Button("Export a backup") { app.attempt { file = BackupFile(data: try $0.backup().encoded()); exporting = true } }
                Button("Import a backup") { importing = true }
            } header: { Text("Your data") } footer: { Text("Your iPhone and Mac don't sync on their own yet. To bring them together, export on one, send the file to the other, and choose Combine. Nothing is counted twice.") }
            SwiftUI.Section("Sample data") {
                Toggle("Show sample data", isOn: .init { app.isDemo } set: { app.setDemo($0) })
                if app.isDemo { Button("Reset sample data") { app.resetDemo() } }
            }
            if !app.isDemo { SwiftUI.Section { Button("Erase everything", role: .destructive) { confirmErase = true } } }
            SwiftUI.Section { LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") } footer: { Text("Resolve has no account, ads, tracking or network access. Backups are plain files, so keep them somewhere private.") }
        }
        .formStyle(.grouped).toggleStyle(SwitchToggleStyle(tint: Palette.block("green"))).navigationTitle("Settings").toolbarTitleDisplayMode(.inline)
        .task { if !app.isDemo { app.attempt { try $0.addSuggestedReminders() } }; denied = await Notifier.isDenied() }
        .fileExporter(isPresented: $exporting, document: file, contentType: .json, defaultFilename: "Resolve \(store.today)") { if case .failure(let e) = $0 { app.message = e.localizedDescription } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
            do {
                let url = try r.get(), open = url.startAccessingSecurityScopedResource(); defer { if open { url.stopAccessingSecurityScopedResource() } }
                let d = try Data(contentsOf: url), b = try Backup.decode(d)
                summary = "Saved \(b.exportedAt.formatted(date: .abbreviated, time: .shortened)), with \(b.goals.count) goals, \(b.quests.count) quests and \(Ledger.balance(b.ledger).formatted()) XP."; incoming = d
            } catch { app.message = error.localizedDescription }
        }
        .confirmationDialog("Import this backup?", isPresented: .init { incoming != nil } set: { if !$0 { incoming = nil } }, titleVisibility: .visible) {
            Button("Combine with what's here") { apply(.merge) }; Button("Replace what's here", role: .destructive) { apply(.replace) }; Button("Cancel", role: .cancel) {}
        } message: { Text("\(summary) A copy of your current data is saved first.") }
        .confirmationDialog("Erase everything?", isPresented: $confirmErase, titleVisibility: .visible) { Button("Erase everything", role: .destructive) { app.attempt { try app.safetyCopy(); try $0.eraseAll() } } } message: { Text("This removes your goals, quests, XP and reflections from this device. Export a backup first if you might want them back.") }
    }
    private func apply(_ mode: ResolveStore.ImportMode) { guard let d = incoming else { return }; incoming = nil; if app.attempt({ try app.safetyCopy(); try $0.restore(d, mode: mode) }) { app.refresh() } }
}

private struct ReminderRow: View {
    @Bindable var reminder: Reminder
    let changed: () -> Void
    @Environment(ResolveStore.self) private var store
    var body: some View {
        let p = try? store.profile, quiet = p.map { ReminderPlan.isQuiet(reminder.minute, start: $0.quietStart, end: $0.quietEnd) } ?? false
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: .init { reminder.enabled } set: { reminder.enabled = $0; changed() }) { Text(reminder.title); Text(reminder.monthDay.map { Recurrence.monthly($0).text } ?? (reminder.weekdays.isEmpty ? "Every day" : Recurrence.weekly(Set(reminder.weekdays)).text)).font(.footnote).foregroundStyle(Palette.secondary) }
            if reminder.enabled { DatePicker("Time", selection: Binding { reminder.minute } set: { reminder.minute = $0; changed() }.time, displayedComponents: .hourAndMinute); if quiet { Text("This time is inside quiet hours, so it won't be sent.").font(.footnote).foregroundStyle(Palette.secondary) } }
        }
    }
}

enum Notifier {
    /// Asks only when a reminder is first turned on.
    @MainActor static func allow() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge])) ?? false }
    @MainActor static func isDenied() async -> Bool { await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
    /// Replaces everything pending with the current plan.
    @MainActor static func sync(_ store: ResolveStore) {
        guard let plan = try? store.upcomingReminders() else { return }
        let c = UNUserNotificationCenter.current(); c.removeAllPendingNotificationRequests()
        for e in plan {
            let m = UNMutableNotificationContent(); m.title = e.title; m.body = e.body
            let when = DateComponents(year: e.day.year, month: e.day.month, day: e.day.dayOfMonth, hour: e.minute / 60, minute: e.minute % 60)
            c.add(UNNotificationRequest(identifier: e.id, content: m, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}
