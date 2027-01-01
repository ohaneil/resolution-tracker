import Foundation
import SwiftData
import Testing
@testable import ResolveData
import ResolveDomain

func day(_ v: Int) -> Day { Day(value: v)! }

@MainActor final class Clock { var now = day(20270309).date(minutes: 15 * 60, in: TimeZone(identifier: "America/Los_Angeles")!) }

@MainActor func makeStore(_ clock: Clock = Clock(), url: URL? = nil) throws -> ResolveStore {
    try ResolveStore(container: ResolveStore.container(url: url), now: { clock.now }, timeZone: { TimeZone(identifier: "America/Los_Angeles")! })
}
extension ResolveStore {
    func add(_ title: String, _ difficulty: Difficulty = .standard, on d: Int = 20270309, priority: Bool = false, every r: Recurrence? = nil) throws -> UUID {
        var q = QuestDraft(day: day(d)); q.title = title; q.difficulty = difficulty; q.isPriority = priority; q.recurrence = r; return try saveQuest(q)
    }
    func occ(_ q: UUID, _ d: Int = 20270309) throws -> String { try #require(try occurrences(of: q).first { $0.scheduledDay == d }).id }
}

@MainActor @Suite struct StoreTests {
    @Test func completingAwardsOnceHoweverOftenItIsTapped() throws {
        let s = try makeStore(), id = try s.occ(try s.add("A", .major))
        for _ in 0..<5 { try s.complete(id) }
        #expect(s.standing.xp == 50); try s.undo(id); try s.undo(id); #expect(s.standing.xp == 0)
        try s.complete(id); #expect(s.standing.xp == 50); #expect(try s.ledger().count == 3)
    }
    @Test func changingDifficultyBetweenUndoAndRedoKeepsOriginal() throws {
        let s = try makeStore(), q = try s.add("A", .routine), id = try s.occ(q)
        try s.complete(id); try s.undo(id)
        var d = QuestDraft(try #require(try s.all(Quest.self).first)); d.difficulty = .major; try s.saveQuest(d, id: q)
        try s.complete(id); #expect(s.standing.xp == 20)
    }
    @Test func dailyBonusNeedsEveryPlannedPriority() throws {
        let s = try makeStore(), a = try s.occ(try s.add("A", priority: true)), b = try s.occ(try s.add("B", priority: true)), c = try s.occ(try s.add("C"))
        try s.complete(c); #expect(s.standing.xp == 30)          // no bonus from ordinary quests
        try s.complete(a); #expect(s.standing.xp == 60); try s.complete(b); #expect(s.standing.xp == 140)
        try s.undo(b); #expect(s.standing.xp == 60); try s.complete(b); #expect(s.standing.xp == 140)
    }
    @Test func planningMoreNeverTakesBackABonus() throws {
        let s = try makeStore(); try s.complete(try s.occ(try s.add("A", priority: true))); #expect(s.standing.xp == 80)
        _ = try s.add("Later", priority: true); try s.complete(try s.occ(try s.add("C"))); #expect(s.standing.xp == 110)
    }
    @Test func skippingNeverCostsXP() throws {
        let s = try makeStore(), a = try s.occ(try s.add("A")), b = try s.occ(try s.add("B", priority: true))
        try s.complete(a); try s.skip(b); #expect(s.standing.xp == 30); try s.skip(a); #expect(s.standing.xp == 30)
    }
    @Test func rankUpUndoAndRedoAtABoundary() throws {
        let s = try makeStore(); let g = try s.saveGoal({ var d = GoalDraft(start: day(20270101)); d.title = "G"; return d }())
        let m = try s.saveMilestone(goalID: g, title: "M", criteria: "", target: nil, earnsXP: true)
        try s.setMilestoneCompleted(m, true); #expect(s.standing.rank.name == "Bronze II"); #expect(s.rankUp?.name == "Bronze II")
        let first = try #require(try s.all(RankRecord.self).first).reachedAt
        try s.setMilestoneCompleted(m, false); #expect(s.standing.rank.name == "Bronze I"); #expect(try s.all(RankRecord.self).first?.corrected == true)
        try s.setMilestoneCompleted(m, true); let r = try s.all(RankRecord.self); #expect(r.count == 1); #expect(r[0].corrected == false); #expect(r[0].reachedAt == first)
    }
    @Test func goalIsRewardedOnceEvenAfterArchiving() throws {
        let s = try makeStore(), g = try s.saveGoal({ var d = GoalDraft(start: day(20270101)); d.title = "G"; return d }())
        try s.setGoalCompleted(g, true); try s.setGoalCompleted(g, true); try s.setGoalArchived(g, true); #expect(s.standing.xp == 2_000)
        try s.setGoalArchived(g, false); #expect(try s.all(Goal.self).first?.status == .completed); #expect(s.standing.xp == 2_000)
    }
    @Test func occurrencesAreStableAndGenerateOnce() throws {
        let s = try makeStore(), q = try s.add("R", .routine, on: 20270301, every: .daily)
        try s.generate(from: day(20270301), through: day(20270331)); try s.generate(from: day(20270310), through: day(20270320))
        #expect(try s.occurrences(of: q).count == 31); #expect(Set(try s.occurrences(of: q).map(\.id)).count == 31)
    }
    @Test func movedOccurrenceIsNotRegenerated() throws {
        let s = try makeStore(), q = try s.add("R", .routine, every: .daily); try s.generate(from: day(20270309), through: day(20270312))
        let id = try s.occ(q); try s.reschedule(id, to: day(20270320)); try s.generate(from: day(20270309), through: day(20270312))
        #expect(try s.occurrences(of: q).filter { $0.scheduledDay == 20270309 }.isEmpty); #expect(try s.occurrences(of: q).count == 4)
    }
    @Test func reschedulingCannotFarmXP() throws {
        let s = try makeStore(), id = try s.occ(try s.add("A"))
        try s.complete(id); try s.reschedule(id, to: day(20270308)); #expect(s.standing.xp == 30)
        try s.undo(id); try s.reschedule(id, to: day(20270308)); try s.complete(id); #expect(s.standing.xp == 30)
    }
    @Test func backfillUsesItsScheduledDayAndFutureIsRefused() throws {
        let s = try makeStore(), past = try s.occ(try s.add("P", on: 20270305), 20270305), later = try s.occ(try s.add("F", on: 20270310), 20270310)
        try s.complete(past); #expect(try s.ledger().first?.day == day(20270305))
        #expect(throws: StoreError.futureCompletion) { try s.complete(later) }; #expect(s.standing.xp == 30)
    }
    @Test func editingScheduleKeepsHistory() throws {
        let s = try makeStore(), q = try s.add("R", .routine, on: 20270308, every: .daily); try s.generate(from: day(20270308), through: day(20270314))
        try s.complete(try s.occ(q, 20270308))
        var d = QuestDraft(try #require(try s.all(Quest.self).first)); d.recurrence = .weekly([4]); try s.saveQuest(d, id: q)
        try s.generate(from: day(20270308), through: day(20270314))
        #expect(try s.occurrences(of: q).map(\.scheduledDay) == [20270308, 20270310]); #expect(s.standing.xp == 20)
    }
    @Test func editingAOneTimeDateMovesIt() throws {
        let s = try makeStore(), q = try s.add("A"); var d = QuestDraft(try #require(try s.all(Quest.self).first)); d.day = day(20270312); try s.saveQuest(d, id: q)
        try s.generate(from: day(20270301), through: day(20270331)); #expect(try s.occurrences(of: q).map(\.scheduledDay) == [20270312])
    }
    @Test func weeklyTargetFollowsCompletions() throws {
        let s = try makeStore(); var ids: [String] = []; for i in 0..<3 { ids.append(try s.occ(try s.add("\(i)", .routine))) }
        try s.setWeeklyTarget(3, week: day(20270309)); for i in ids { try s.complete(i) }; #expect(s.standing.xp == 210)
        try s.undo(ids[0]); #expect(s.standing.xp == 40); #expect(throws: StoreError.badTarget) { try s.setWeeklyTarget(1, week: day(20270309)) }
    }
    @Test func weeklyReflectionCountsOnce() throws {
        let s = try makeStore(); try s.saveReflection(day(20270309), weekly: true, wentWell: " ", obstacles: "", next: ""); #expect(s.standing.xp == 0)
        for d in [20270308, 20270311, 20270314] { try s.saveReflection(day(d), weekly: true, wentWell: "x", obstacles: "", next: "") }; #expect(s.standing.xp == 50)
        try s.saveReflection(day(20270309), weekly: false, wentWell: "x", obstacles: "", next: ""); #expect(s.standing.xp == 50)
    }
    @Test func restDaysCanBeUsualOrOneOff() throws {
        let s = try makeStore(); try s.updateProfile { $0.restWeekdays = [1] }; #expect(try s.isRest(day(20270314)))
        try s.setRest(day(20270314), false); #expect(try !s.isRest(day(20270314))); try s.setRest(day(20270309), true); #expect(try s.isRest(day(20270309)))
    }
    @Test func badInputIsRefused() throws {
        let s = try makeStore(); #expect(throws: StoreError.emptyTitle) { try s.saveQuest(QuestDraft(day: day(20270309))) }
        var g = GoalDraft(start: day(20270309)); g.title = "G"; g.target = day(20270101); #expect(throws: StoreError.badDates) { try s.saveGoal(g) }
        g.target = nil; g.metricTarget = 0; #expect(throws: StoreError.badMetric) { try s.saveGoal(g) }; #expect(try s.all(Goal.self).isEmpty)
    }
    @Test func dataSurvivesReopening() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }; let url = dir.appending(path: "r.store")
        let id: String = try { let s = try makeStore(url: url); let i = try s.occ(try s.add("A")); try s.complete(i); return i }()
        let again = try makeStore(url: url); #expect(again.standing.xp == 30); try again.complete(id); #expect(again.standing.xp == 30)
    }
    @Test func progressIsNeverInvented() {
        let now = Date.now, g = Goal(title: "G", startDay: day(20270101), now: now); #expect(GoalProgress.of(g, milestones: []).fraction == nil)
        g.metricStart = 3.5; g.metricTarget = 3.8; g.metricCurrent = 3.62; #expect(abs(GoalProgress.of(g, milestones: []).fraction! - 0.4) < 1e-9)
        g.metricStart = 200; g.metricTarget = 180; g.metricCurrent = 190; #expect(GoalProgress.of(g, milestones: []).fraction == 0.5)
    }
}
