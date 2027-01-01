import Foundation
import Testing
@testable import ResolveDomain

private let t0 = Date(timeIntervalSince1970: 1_798_800_000)
private func day(_ v: Int) -> Day { Day(value: v)! }

@Suite struct DayTests {
    @Test func rejectsImpossibleDates() {
        #expect(Day(value: 20270229) == nil); #expect(Day(value: 20280229) != nil)
        #expect(Day(year: 2027, month: 4, day: 31) == nil); #expect(Day(year: 2027, month: 13, day: 1) == nil)
    }
    @Test func crossesMonthYearAndDaylightSaving() {
        #expect(day(20271231).adding(days: 1) == day(20280101))
        #expect(day(20270313).adding(days: 1) == day(20270314)); #expect(day(20270314).adding(days: 1) == day(20270315))
        #expect(day(20270101).days(until: day(20280101)) == 365)
    }
    @Test func sameInstantIsDifferentDayByZone() {
        let d = day(20270309).date(minutes: 23 * 60 + 30, in: TimeZone(identifier: "America/Los_Angeles")!)
        #expect(Day(d, in: TimeZone(identifier: "America/Los_Angeles")!) == day(20270309))
        #expect(Day(d, in: TimeZone(identifier: "Asia/Tokyo")!) == day(20270310))
    }
    @Test func skippedClockTimeStaysOnItsDay() {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        #expect(Day(day(20270314).date(minutes: 150, in: la), in: la) == day(20270314))
    }
    @Test func weeksStartMonday() {
        #expect(day(20270309).weekday == 3); #expect(day(20270309).startOfWeek == day(20270308))
        #expect(day(20270314).startOfWeek == day(20270308)); #expect(day(20270101).weekKey == "2026-12-28")
    }
    @Test func codesAsText() throws {
        let data = try JSONEncoder().encode([day(20270309)])
        #expect(String(decoding: data, as: UTF8.self) == "[\"2027-03-09\"]")
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([Day].self, from: Data("[\"2027-02-30\"]".utf8)) }
    }
}

@Suite struct RecurrenceTests {
    @Test func monthlyUsesLastDayOfShortMonths() {
        #expect(Recurrence.monthly(31).days(from: day(20270101), through: day(20270430)) == [20270131, 20270228, 20270331, 20270430].map(day))
    }
    @Test func weeklyAcrossDaylightSaving() {
        #expect(Recurrence.weekly([1, 2]).days(from: day(20270310), through: day(20270322)) == [20270314, 20270315, 20270321, 20270322].map(day))
    }
    @Test func dailyYearHasNoGaps() { #expect(Recurrence.daily.days(from: day(20270101), through: day(20271231)).count == 365) }
    @Test(arguments: [Recurrence.daily, .weekly([2, 4, 6]), .monthly(31)]) func codeRoundTrips(_ r: Recurrence) { #expect(Recurrence(code: r.code) == r) }
    @Test(arguments: ["", "weekly:", "weekly:8", "weekly:2,x", "monthly:0", "yearly"]) func badCodesFail(_ c: String) { #expect(Recurrence(code: c) == nil) }
    @Test func occurrenceIDIsStable() {
        let id = UUID()
        #expect(OccurrenceID.make(template: id, originalDay: day(20270309)) == OccurrenceID.make(template: id, originalDay: day(20270309)))
    }
}

@Suite struct RankTests {
    let ladder = RankLadder.standard
    @Test func thresholdsMatchBrief() {
        #expect(ladder.thresholds == [0, 500, 1_000, 1_500, 2_500, 3_500, 4_500, 6_000, 7_500, 9_000, 11_334, 13_667, 16_000, 19_334, 22_667,
                                      26_000, 30_667, 35_334, 40_000, 46_667, 53_334, 60_000])
    }
    @Test(arguments: 0..<22) func exactThresholdAdvances(_ i: Int) {
        #expect(ladder.standing(xp: ladder.thresholds[i]).rank.index == i)
        if i > 0 { #expect(ladder.standing(xp: ladder.thresholds[i] - 1).rank.index == i - 1) }
    }
    @Test func edges() {
        #expect(ladder.standing(xp: 0).progress == 0); #expect(ladder.standing(xp: -50).xp == 0)
        let s = ladder.standing(xp: 7_360)
        #expect(s.rank.name == "Gold II"); #expect(s.xpToNext == 140); #expect(s.next?.name == "Gold III")
        let top = ladder.standing(xp: 1_000_000)
        #expect(top.rank.name == "Legend"); #expect(top.next == nil); #expect(top.xpToNext == nil); #expect(top.progress == 1)
    }
}

@Suite struct LedgerTests {
    func award(_ chain: [LedgerLine], _ kind: AwardKind = .standard, at s: Double = 0, table: RewardTable = .v1) -> LedgerLine? {
        Ledger.award("quest:x", kind: kind, title: "x", day: day(20270309), chain: chain, table: table, now: t0 + s)
    }
    @Test func awardsOnce() throws {
        let a = try #require(award([])); #expect(award([a]) == nil); #expect(Ledger.balance([a, a, a]) == 30)
    }
    @Test func undoAndRedo() throws {
        var c = [try #require(award([]))]
        c.append(try #require(Ledger.reversal(chain: c, now: t0))); #expect(Ledger.balance(c) == 0); #expect(Ledger.reversal(chain: c, now: t0) == nil)
        c.append(try #require(award(c))); #expect(Ledger.balance(c) == 30); #expect(award(c) == nil); #expect(Set(c.map(\.key)).count == 3)
    }
    @Test func redoKeepsOriginalAmount() throws {
        var c = [try #require(award([]))]; c.append(try #require(Ledger.reversal(chain: c, now: t0)))
        let newer = RewardTable(version: 2, amounts: [.standard: 999, .major: 999])
        let again = try #require(award(c, .major, table: newer)); #expect(again.delta == 30); #expect(again.rewardVersion == 1)
    }
    @Test func twoDevicesMergeToOneAward() throws {
        let a = try #require(award([], at: 0)), b = try #require(award([], at: 60))
        #expect(Ledger.merge([a], [b]) == Ledger.merge([b], [a])); #expect(Ledger.balance(Ledger.merge([a], [b])) == 30)
    }
    @Test func mergeConvergesInAnyOrder() throws {
        let a = try #require(award([])), r = try #require(Ledger.reversal(chain: [a], now: t0 + 1)), again = try #require(award([a, r], at: 2))
        let full = [a, r, again]
        for shuffled in [[again, a, r], [r, again, a], [a, again, r]] { #expect(Ledger.balance(shuffled) == 30); #expect(Ledger.merge(shuffled, [a, r]) == Ledger.merge([a], full)) }
        #expect(Ledger.balance([r]) == 0)
    }
    @Test func differingAmountsStillCancel() throws {
        let small = try #require(award([], .routine, at: 5)), big = try #require(award([], .major, at: 1))
        let undoSmall = try #require(Ledger.reversal(chain: [small], now: t0 + 9))
        #expect(Ledger.balance(Ledger.merge([small, undoSmall], [big])) == 0)
    }
}

/// Estimates where realistic weeks lead after 52 weeks. Run with `swift test --filter Simulation`.
@Suite struct SimulationTests {
    struct Pattern: Sendable { var name: String, routines, standard, major, bonusDays: Int, targetEvery, reflectEvery, milestones, goals, weeksOff: Int }
    static let light = Pattern(name: "Light", routines: 5, standard: 3, major: 0, bonusDays: 2, targetEvery: 4, reflectEvery: 4, milestones: 3, goals: 1, weeksOff: 8)
    static let balanced = Pattern(name: "Balanced", routines: 10, standard: 6, major: 2, bonusDays: 4, targetEvery: 2, reflectEvery: 2, milestones: 8, goals: 2, weeksOff: 6)
    static let strong = Pattern(name: "Strong", routines: 15, standard: 9, major: 4, bonusDays: 5, targetEvery: 1, reflectEvery: 1, milestones: 12, goals: 3, weeksOff: 4)
    func yearXP(_ p: Pattern) -> Int {
        let t = RewardTable.v1, active = 52 - p.weeksOff
        let weekly = p.routines * t.xp(for: .routine) + p.standard * t.xp(for: .standard) + p.major * t.xp(for: .major) + p.bonusDays * t.xp(for: .dailyPriorities)
        return active * weekly + active / p.targetEvery * t.xp(for: .weeklyTarget) + active / p.reflectEvery * t.xp(for: .weeklyReflection) + p.milestones * t.xp(for: .milestone) + p.goals * t.xp(for: .goal)
    }
    @Test func yearOutcomes() {
        let r = [Self.light, .init(name: "Balanced", routines: 10, standard: 6, major: 2, bonusDays: 4, targetEvery: 2, reflectEvery: 2, milestones: 8, goals: 2, weeksOff: 6), Self.strong].map { ($0.name, RankLadder.standard.standing(xp: yearXP($0))) }
        for (n, s) in r { print("SIM \(n): \(s.xp) XP, \(s.rank.name)") }
        #expect(r[0].1.rank.tier >= .gold); #expect(r[1].1.rank.tier >= .elite); #expect(r[1].1.rank < r[2].1.rank)
    }
}
extension Tier: Comparable { public static func < (a: Tier, b: Tier) -> Bool { a.rawValue < b.rawValue } }
