import Foundation
import Testing
@testable import ResolveData
import ResolveDomain
import SwiftData

@MainActor @Suite struct BackupTests {
    func normalized(_ b: Backup) -> Backup { var b = Backup.merge(b, b); b.exportedAt = .distantPast; return b }

    /// Two devices that start from the same data.
    func pair(_ clock: Clock) throws -> (ResolveStore, ResolveStore, String, String) {
        let a = try makeStore(clock), q1 = try a.add("One", priority: true), q2 = try a.add("Two", .major)
        let b = try makeStore(clock); try b.restore(try a.backup().encoded(), mode: .replace)
        return (a, b, try a.occ(q1), try a.occ(q2))
    }
    func sync(_ a: ResolveStore, _ b: ResolveStore) throws {
        let fromA = try a.backup().encoded(), fromB = try b.backup().encoded()
        try a.restore(fromB, mode: .merge); try b.restore(fromA, mode: .merge)
        #expect(normalized(try a.backup()) == normalized(try b.backup()))
    }

    @Test func roundTripKeepsEverything() throws {
        let (a, b, one, _) = try pair(Clock()); try a.complete(one); try a.setRest(day(20270314), true); try a.saveReflection(day(20270309), weekly: true, wentWell: "x", obstacles: "y", next: "z")
        try b.restore(try a.backup().encoded(), mode: .replace)
        #expect(normalized(try a.backup()) == normalized(try b.backup())); #expect(b.standing.xp == a.standing.xp); #expect(a.standing.xp == 130)
    }
    @Test func sameQuestOnBothDevicesCountsOnce() throws {
        let clock = Clock(), (a, b, one, two) = try pair(clock)
        try a.complete(one); clock.now += 60; try b.complete(one); try b.complete(two); try sync(a, b)
        #expect(a.standing.xp == 130); #expect(b.standing.xp == 130); try sync(a, b); #expect(a.standing.xp == 130)
    }
    @Test func undoOnOneDeviceReachesTheOther() throws {
        let clock = Clock(), (a, b, one, _) = try pair(clock)
        try a.complete(one); try sync(a, b); clock.now += 60; try b.undo(one); try sync(a, b); #expect(a.standing.xp == 0); #expect(try a.all(Occurrence.self).allSatisfy { $0.status == .pending })
        clock.now += 60; try a.complete(one); try sync(a, b); #expect(b.standing.xp == 80)
    }
    @Test func completionBeatsASkipMadeElsewhere() throws {
        let clock = Clock(), (a, b, _, two) = try pair(clock)
        try a.complete(two); clock.now += 60; try b.skip(two); try sync(a, b); #expect(a.standing.xp == 50); #expect(try b.all(Occurrence.self).first { $0.id == two }?.status == .completed)
    }
    @Test func newestEditWinsAndOfflineAdditionsSurvive() throws {
        let clock = Clock(), (a, b, _, _) = try pair(clock), q = try #require(try a.all(Quest.self).first { $0.title == "Two" })
        var d = QuestDraft(q); d.title = "Old edit"; try a.saveQuest(d, id: q.id); clock.now += 60; d.title = "New edit"; try b.saveQuest(d, id: q.id); _ = try a.add("Only A"); _ = try b.add("Only B")
        try sync(a, b); #expect(Set(try a.all(Quest.self).map(\.title)) == ["One", "New edit", "Only A", "Only B"])
    }
    @Test func deletedMilestoneStaysDeleted() throws {
        let clock = Clock(), a = try makeStore(clock); var g = GoalDraft(start: day(20270101)); g.title = "G"
        let m = try a.saveMilestone(goalID: try a.saveGoal(g), title: "M", criteria: "", target: nil, earnsXP: true)
        let b = try makeStore(clock); try b.restore(try a.backup().encoded(), mode: .replace); clock.now += 60; try a.deleteMilestone(m); try sync(a, b); #expect(try b.all(Milestone.self).isEmpty)
    }
    @Test func goalHistoryIsKeptAndOlderFilesStillOpen() throws {
        let clock = Clock(), a = try makeStore(clock); var g = GoalDraft(start: day(20270301)); g.title = "N"; g.metricStart = 0; g.metricCurrent = 2; g.metricTarget = 10
        let id = try a.saveGoal(g); try a.setMetric(id, 3); try a.setMetric(id, 4); clock.now += 3 * 86_400; try a.setMetric(id, 6); clock.now += 3 * 86_400
        func rows(_ s: ResolveStore) throws -> [Double] { try s.metricHistory(try #require(try s.goals().first)).map(\.value) }
        #expect(try rows(a) == [0, 4, 6, 6]); let b = try makeStore(clock); try sync(a, b); #expect(try rows(b) == [0, 4, 6, 6])
        var old = try #require(try JSONSerialization.jsonObject(with: a.backup().encoded()) as? [String: Any]); old["version"] = 1; old["metricPoints"] = nil
        try b.restore(JSONSerialization.data(withJSONObject: old), mode: .replace); #expect(try rows(b) == [0, 6])
    }
    /// Opens a file saved by the first version of the app and checks nothing is lost.
    @Test func versionOneStoreUpgradesInPlace() throws {
        let url = URL.temporaryDirectory.appending(path: "upgrade-\(UUID()).store"), schema = Schema(versionedSchema: SchemaV1.self)
        try { let c = ModelContext(try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))); c.insert(Goal(title: "Kept", startDay: day(20270101), now: .now)); try c.save() }()
        let s = try makeStore(url: url); #expect(try s.goals().map(\.title) == ["Kept"]); var g = GoalDraft(start: day(20270101)); g.title = "New"; g.metricTarget = 3; try s.saveGoal(g); #expect(try s.all(MetricPoint.self).count == 1)
    }
    @Test func chartNumbersAddUp() throws {
        let s = try makeStore(); try s.loadDemo(); let xp = s.standing.xp
        #expect(try s.xpSources().reduce(0) { $0 + $1.xp } == xp); #expect(try s.weeklyXP(40).reduce(0, +) == xp); #expect(try s.routineWeek().rows.count == 5); #expect(try s.forecast()?.tier == .platinum)
        let bot = try #require(try s.goals().first { $0.title.hasPrefix("District") }); #expect(try s.goalWork(bot.id, weeks: 8).reduce(0, +) > 8); #expect(try !s.upcoming(bot.id).isEmpty)
    }
    @Test func aDayCreatedLaterNeverOverridesAnEdit() throws {
        let clock = Clock(), a = try makeStore(clock), q = try a.add("R", every: .daily), b = try makeStore(clock); try b.restore(try a.backup().encoded(), mode: .replace)
        let id = OccurrenceID.make(template: q, originalDay: day(20270310))
        clock.now += 60; try a.generate(from: day(20270310), through: day(20270310)); try a.reschedule(id, to: day(20270312))
        clock.now += 600_000; try b.generate(from: day(20270310), through: day(20270310)); try sync(a, b)
        #expect(try b.item(id)?.day == day(20270312))
    }
    @Test func aNewDeviceKeepsSettingsFromTheOther() throws {
        let clock = Clock(), a = try makeStore(clock); try a.updateProfile { $0.restWeekdays = [1, 7] }; clock.now += 600_000
        let b = try makeStore(clock); try b.finishOnboarding(); try sync(a, b); #expect(try a.profile.restWeekdays == [1, 7]); #expect(try a.profile.onboarded)
    }
    /// Writes the sample data for the web tests to open. web/test/run.sh sets the path.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RESOLVE_MAC_BACKUP"] != nil)) func writesABackupForTheWeb() throws {
        try DemoData.make(today: day(20270101), zone: .current).encoded().write(to: URL(filePath: ProcessInfo.processInfo.environment["RESOLVE_MAC_BACKUP"]!))
    }
    /// Reads a file written by the web app. web/test/run.sh sets the path.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RESOLVE_WEB_BACKUP"] != nil)) func opensAWebBackup() throws {
        let data = try Data(contentsOf: URL(filePath: ProcessInfo.processInfo.environment["RESOLVE_WEB_BACKUP"]!)), file = try Backup.decode(data), s = try makeStore()
        try s.restore(data, mode: .replace); #expect(s.standing.xp == Ledger.balance(file.ledger)); #expect(s.standing.xp > 0); try s.restore(data, mode: .merge); #expect(s.standing.xp == Ledger.balance(file.ledger))
        print("WEB BACKUP \(s.standing.xp) XP, \(file.occurrences.count) quest days")
    }
    @Test func badFilesChangeNothing() throws {
        let (a, _, one, _) = try pair(Clock()); try a.complete(one); let before = normalized(try a.backup())
        #expect(throws: BackupError.notABackup) { try a.restore(Data("hello".utf8), mode: .replace) }; #expect(throws: BackupError.notABackup) { try a.restore(Data("{}".utf8), mode: .merge) }
        var newer = try a.backup(); newer.version = 99; #expect(throws: BackupError.newerVersion(99)) { try a.restore(try newer.encoded(), mode: .replace) }
        var orphan = try a.backup(); orphan.quests = []; #expect(throws: BackupError.self) { try a.restore(try orphan.encoded(), mode: .replace) }
        var twice = try a.backup(); twice.ledger += twice.ledger; #expect(throws: BackupError.self) { try a.restore(try twice.encoded(), mode: .merge) }
        #expect(normalized(try a.backup()) == before); #expect(a.standing.xp == 80)
    }
}
