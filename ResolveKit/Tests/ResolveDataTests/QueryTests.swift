import Foundation
import Testing
@testable import ResolveData
import ResolveDomain

@MainActor @Suite struct QueryTests {
    @Test func consistencyLeavesOutRestSkippedAndToday() throws {
        let s = try makeStore(), q = try s.add("R", .routine, on: 20270308, every: .daily), one = try s.add("X", on: 20270308); try s.generate(from: day(20270308), through: day(20270314))
        let before = try s.weekStats(last: 1)[0]
        #expect(before.week == day(20270308)); #expect(before.completed == 0); #expect(before.eligible == 2)
        try s.skip(try s.occ(one, 20270308)); try s.setRest(day(20270308), true)
        let rested = try s.weekStats(last: 1)[0]; #expect(rested.eligible == 0)
        try s.complete(try s.occ(q, 20270308))
        let after = try s.weekStats(last: 1)[0]
        #expect(after.completed == 1); #expect(after.eligible == 1); #expect(after.xp == 20)
    }
    @Test func onlyOneTimeQuestsCarryOver() throws {
        let s = try makeStore(); _ = try s.add("R", .routine, on: 20270301, every: .daily); _ = try s.add("Old", on: 20270302); try s.generate(from: day(20270301), through: day(20270312)); #expect(try s.carriedOver().map(\.title) == ["Old"])
    }
    @Test func editingAMovedQuestStartsFromItsNewDate() throws {
        let s = try makeStore(), q = try s.add("A"); try s.reschedule(try s.occ(q), to: day(20270311)); let i = try #require(try s.items(from: day(20270311), through: day(20270311)).first)
        var d = try #require(try s.questDraft(i)); #expect(d.day == day(20270311)); d.title = "B"; try s.saveQuest(d, id: q); #expect(try s.item(i.id)?.day == day(20270311)); #expect(try s.item(i.id)?.title == "B")
    }
    @Test func demoIsValidAndRanked() throws {
        let s = try makeStore(); try s.loadDemo(); #expect(s.standing.rank > Rank(index: 3)!); #expect(try s.rankHistory().first?.rank == s.standing.rank); #expect(try s.goals().count == 5); print("SIM demo \(s.standing)")
    }
    @Test(arguments: [(1260, false), (1320, true), (0, true), (419, true), (420, false)] as [(Int, Bool)]) func quietHoursCrossMidnight(_ m: Int, _ quiet: Bool) { #expect(ReminderPlan.isQuiet(m, start: 22 * 60, end: 7 * 60) == quiet) }
    @Test func remindersRespectScheduleRestAndQuiet() throws {
        let s = try makeStore(); try s.addSuggestedReminders(); try s.addSuggestedReminders(); let all = try s.all(Reminder.self); #expect(all.count == 5); #expect(try s.upcomingReminders().isEmpty)
        let evening = try #require(all.first { $0.title == "Evening review" }); evening.enabled = true; try s.saveReminder(evening); try s.setRest(day(20270310), true)
        #expect(try s.upcomingReminders().prefix(2).map(\.day) == [day(20270309), day(20270311)]); evening.minute = 23 * 60; try s.saveReminder(evening); #expect(try s.upcomingReminders().isEmpty)
        evening.minute = 8 * 60; try s.saveReminder(evening); #expect(try s.upcomingReminders().first?.day == day(20270311)); for r in all { r.enabled = true; try s.saveReminder(r) }; #expect(try s.upcomingReminders().count == 60)
    }
}
