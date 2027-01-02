import Foundation
import ResolveDomain

/// Made-up sample data, kept in its own file and never mixed with real goals.
public enum DemoData {
    public static func make(today: Day, zone: TimeZone) -> Backup {
        let start = today.startOfWeek.adding(days: -63), t0 = start.date(in: zone)
        var n = 0
        func id() -> UUID { n += 1; return UUID(uuidString: String(format: "DE000000-0000-4000-8000-%012d", n))! }
        var b = Backup(exportedAt: today.date(in: zone))
        b.profile = .init(ownerID: id(), restWeekdays: [1], quietStart: 22 * 60, quietEnd: 7 * 60, onboarded: true, createdAt: t0, updatedAt: t0)
        let cats = [("School", "blue"), ("Robotics", "orange"), ("Scouting", "green"), ("Making", "plum"), ("Routine", "gray")].enumerated().map { i, c in Backup.CategoryR(id: id(), name: c.0, color: c.1, order: i, archivedAt: nil, updatedAt: t0) }
        b.categories = cats
        func goal(_ title: String, _ c: Int, _ from: Int, _ to: Int?, _ m: (Double, Double, Double)? = nil, unit: String = "", stones: [(String, Bool)] = []) -> UUID {
            let g = id(); b.goals.append(.init(id: g, categoryID: cats[c].id, title: title, notes: "", unit: unit, metricStart: m?.0, metricCurrent: m?.1, metricTarget: m?.2, start: start.adding(days: from), target: to.map(today.adding(days:)),
                isMajor: true, status: .active, completedAt: nil, createdAt: t0 + Double(b.goals.count), updatedAt: t0))
            for (i, s) in stones.enumerated() {
                let day = start.adding(days: 14 + i * 14), at = day.date(minutes: 17 * 60, in: zone), sid = id()
                b.milestones.append(.init(id: sid, goalID: g, title: s.0, criteria: "", target: s.1 ? day : today.adding(days: 9 + (i - stones.filter(\.1).count) * 20), earnsXP: true, order: i, completedAt: s.1 ? at : nil, createdAt: t0, updatedAt: t0))
                if s.1 { b.ledger.append(line(Subject.milestone(sid), .milestone, s.0, day, at)) }
            }
            return g
        }
        func line(_ s: String, _ k: AwardKind, _ t: String, _ d: Day, _ at: Date) -> LedgerLine { .init(subject: s, kind: k, cycle: 0, isReversal: false, delta: RewardTable.v1.xp(for: k), title: t, day: d, createdAt: at, rewardVersion: 1) }
        let gpa = goal("Raise GPA to 3.80", 0, 0, 95, (3.5, 3.62, 3.8)), bot = goal("District robotics event", 1, 3, 18, stones: [("Drivetrain runs", true), ("Intake finished", true), ("Robot passes inspection", false)])
        b.metricPoints = [(9, 3.52), (17, 3.51), (26, 3.55), (34, 3.58), (43, 3.57), (52, 3.6), (60, 3.62)].map { let day = start.adding(days: $0.0); return .init(id: "\(gpa.uuidString)|\(day)", goalID: gpa, day: day, value: $0.1, updatedAt: t0) }
        let eagle = goal("Reach Eagle Scout", 2, 0, 250, (0, 14, 21), unit: "merit badges"); _ = goal("Launch a small app", 3, 20, 170, stones: [("Sketch the screens", true), ("First working build", false), ("Ten testers", false)]); _ = goal("Steadier sleep", 4, 0, nil)
        func quest(_ title: String, _ c: Int, _ d: Difficulty, _ day: Day, _ min: Int?, _ dur: Int? = nil, rec: Recurrence? = nil, pri: Bool = false, goal: UUID? = nil, done: (Day) -> Bool, notes: String = "") {
            let q = id(); b.quests.append(.init(id: q, goalID: goal, milestoneID: nil, categoryID: cats[c].id, title: title, notes: notes, difficulty: d, recurrence: rec?.code, start: day, end: nil, startMinute: min, durationMinutes: dur, isPriority: pri, archivedAt: nil, createdAt: t0, updatedAt: t0))
            for x in rec?.days(from: day, through: today) ?? [day] {
                let o = OccurrenceID.make(template: q, originalDay: x), ok = x <= today && done(x), at = x.date(minutes: (min ?? 18 * 60) + 20, in: zone)
                b.occurrences.append(.init(id: o, questID: q, original: x, scheduled: x, status: ok ? .completed : .pending, isPriority: pri, completedAt: ok ? at : nil, updatedAt: t0))
                if ok { b.ledger.append(line(Subject.quest(o), d.awardKind, title, x, at)) }
            }
        }
        // A fixed pattern, so the sample looks lived-in and is the same every time.
        func usual(_ every: Int) -> (Day) -> Bool { { $0 < today && start.days(until: $0) % every != every - 1 } }
        quest("Morning stretch", 4, .routine, start, 7 * 60, rec: .weekly([2, 3, 4, 5, 6, 7]), done: { $0 == today || usual(5)($0) })
        quest("Read 20 pages", 4, .routine, start, 20 * 60 + 30, rec: .weekly([2, 3, 4, 5, 6, 7]), done: usual(4))
        quest("Lights out by 10:15", 4, .routine, start, 22 * 60 + 15, rec: .weekly([2, 3, 4, 5, 6]), done: usual(3))
        quest("Calculus practice", 0, .standard, start, 14 * 60 + 40, 45, rec: .weekly([2, 4, 6]), goal: gpa, done: usual(6))
        quest("Build session", 1, .major, start, 15 * 60 + 30, 120, rec: .weekly([3, 5]), goal: bot, done: usual(7))
        quest("Calculus problem set 6", 0, .standard, today, 14 * 60 + 40, 45, pri: true, goal: gpa, done: { _ in true })
        quest("Test the intake at practice", 1, .major, today, 15 * 60 + 30, 120, pri: true, goal: bot, done: { _ in false }, notes: "Run twenty cycles with the new rollers. Write down every jam.")
        quest("Draft the Eagle project plan", 2, .standard, today, 19 * 60, 60, pri: true, goal: eagle, done: { _ in false })
        quest("History reading, chapter 14", 0, .standard, today.adding(days: 1), 16 * 60, 45, done: { _ in false }); quest("Wire the limit switch", 1, .major, today.adding(days: 1), 17 * 60, 90, goal: bot, done: { _ in false })
        quest("Troop meeting", 2, .standard, today.adding(days: 2), 19 * 60, 90, goal: eagle, done: { _ in false }); quest("App sign-in screen", 3, .major, today.adding(days: 3), 10 * 60, 120, done: { _ in false })
        b.ledger.sort { ($0.createdAt, $0.key) < ($1.createdAt, $1.key) }
        var xp = 0, best = 0
        for l in b.ledger { xp += l.delta; let i = RankLadder.standard.standing(xp: xp).rank.index; while best < i { best += 1; b.ranks.append(.init(index: best, reachedAt: l.createdAt, trigger: l.key, corrected: false)) } }
        return b
    }
}
extension ResolveStore { public func loadDemo() throws { try restore(try DemoData.make(today: today, zone: timeZone()).encoded(), mode: .replace) } }
