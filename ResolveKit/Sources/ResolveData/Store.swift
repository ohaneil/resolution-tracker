import Foundation
import Observation
import ResolveDomain
import SwiftData

public enum StoreError: LocalizedError, Equatable {
    case emptyTitle, badDates, badMetric, badTarget, missing, futureCompletion
    public var errorDescription: String? {
        switch self {
        case .emptyTitle: "Add a title first."
        case .badDates: "The end date has to be on or after the start date."
        case .badMetric: "Start and target need to be different numbers."
        case .badTarget: "A weekly target needs at least 3 quests."
        case .missing: "That item no longer exists."
        case .futureCompletion: "This is planned for a later day. Move it to today to complete it."
        }
    }
}

public struct QuestDraft: Equatable, Sendable {
    public var title = "", notes = ""
    public var difficulty = Difficulty.standard
    public var day: Day
    public var endDay: Day?
    public var recurrence: Recurrence?
    public var startMinute: Int?
    public var durationMinutes: Int?
    public var isPriority = false
    public var categoryID: UUID?, goalID: UUID?, milestoneID: UUID?
    public init(day: Day) { self.day = day }
    public init(_ q: Quest) {
        title = q.title; notes = q.notes; difficulty = q.difficulty; day = Day(value: q.startDay)!; endDay = q.endDay.flatMap(Day.init(value:))
        recurrence = q.recurrence; startMinute = q.startMinute; durationMinutes = q.durationMinutes; isPriority = q.isPriority
        categoryID = q.categoryID; goalID = q.goalID; milestoneID = q.milestoneID
    }
}

public struct GoalDraft: Equatable, Sendable {
    public var title = "", notes = "", unit = ""
    public var categoryID: UUID?
    public var metricStart: Double?, metricCurrent: Double?, metricTarget: Double?
    public var start: Day, target: Day?
    public var isMajor = true
    public init(start: Day) { self.start = start; target = Day(year: start.year, month: 12, day: 31) }
    public init(_ g: Goal) {
        title = g.title; notes = g.notes; unit = g.unit; categoryID = g.categoryID; metricStart = g.metricStart; metricCurrent = g.metricCurrent
        metricTarget = g.metricTarget; start = Day(value: g.startDay)!; target = g.targetDay.flatMap(Day.init(value:)); isMajor = g.isMajor
    }
}

/// Every change to saved data goes through here, so each rule about XP lives in one place.
@MainActor @Observable public final class ResolveStore {
    public let context: ModelContext
    public let ladder: RankLadder
    public let rewards: RewardTable
    public private(set) var standing: Standing
    /// Goes up after every change. Views read it so they refresh.
    public private(set) var revision = 0
    /// Set when a new rank is reached, for the interface to celebrate once.
    public var rankUp: Rank?
    @ObservationIgnored public var now: () -> Date
    @ObservationIgnored public var timeZone: () -> TimeZone

    public init(container: ModelContainer, ladder: RankLadder = .standard, rewards: RewardTable = .v1,
                now: @escaping () -> Date = Date.init, timeZone: @escaping () -> TimeZone = { .autoupdatingCurrent }) throws {
        context = ModelContext(container); context.autosaveEnabled = false
        self.ladder = ladder; self.rewards = rewards; self.now = now; self.timeZone = timeZone
        standing = ladder.standing(xp: 0)
        if try context.fetchCount(FetchDescriptor<Profile>()) == 0 { let p = Profile(now: now()); p.updatedAt = .distantPast; context.insert(p); try context.save() }
        try refreshStanding()
    }

    public static func container(url: URL?) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV2.self)
        let config = url.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) } ?? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: ResolveMigrationPlan.self, configurations: config)
    }

    public var today: Day { Day(now(), in: timeZone()) }
    public func all<T: PersistentModel>(_: T.Type = T.self) throws -> [T] { try context.fetch(FetchDescriptor<T>()) }
    public var profile: Profile { get throws { try all(Profile.self).first ?? { let p = Profile(now: now()); context.insert(p); return p }() } }

    /// Runs a change as a unit: it is all saved, or none of it is.
    func write<T>(_ body: () throws -> T) throws -> T {
        do { let r = try body(); try context.save(); try refreshStanding(); return r }
        catch { context.rollback(); try? refreshStanding(); throw error }
    }

    // MARK: XP

    public func ledger() throws -> [LedgerLine] { try all(LedgerRow.self).map(\.line) }
    private func chain(_ subject: String) throws -> [LedgerLine] {
        try context.fetch(FetchDescriptor<LedgerRow>(predicate: #Predicate { $0.subject == subject })).map(\.line)
    }
    public func isAwarded(_ subject: String) throws -> Bool { Ledger.isAwarded(try chain(subject)) }

    private func award(_ subject: String, _ kind: AwardKind, title: String, day: Day) throws {
        guard let line = Ledger.award(subject, kind: kind, title: title, day: day, chain: try chain(subject), table: rewards, now: now()) else { return }
        context.insert(LedgerRow(line)); try recordRanks(trigger: line.key)
    }
    private func revoke(_ subject: String) throws {
        guard let line = Ledger.reversal(chain: try chain(subject), now: now()) else { return }
        context.insert(LedgerRow(line)); try recordRanks(trigger: line.key)
    }

    /// Keeps the first date each rank was reached. An undo marks a record as corrected and never deletes it.
    func recordRanks(trigger: String) throws {
        let current = ladder.standing(xp: Ledger.balance(try ledger())).rank.index
        let records = Dictionary(try all(RankRecord.self).map { ($0.index, $0) }, uniquingKeysWith: { a, _ in a })
        for i in 0...current where i > 0 {
            if let r = records[i] { if r.corrected { r.corrected = false } }
            else { context.insert(RankRecord(index: i, reachedAt: now(), triggerKey: trigger)); rankUp = Rank(index: i) }
        }
        for r in records.values where r.index > current && !r.corrected { r.corrected = true }
    }
    func refreshStanding() throws { revision += 1; standing = ladder.standing(xp: Ledger.balance(try ledger())) }

    // MARK: Occurrences

    private func occurrence(_ id: String) throws -> Occurrence {
        guard let o = try context.fetch(FetchDescriptor<Occurrence>(predicate: #Predicate { $0.id == id })).first else { throw StoreError.missing }
        return o
    }
    private func quest(_ id: UUID) throws -> Quest {
        guard let q = try context.fetch(FetchDescriptor<Quest>(predicate: #Predicate { $0.id == id })).first else { throw StoreError.missing }
        return q
    }
    private func occurrences(on day: Day) throws -> [Occurrence] {
        let v = day.value
        return try context.fetch(FetchDescriptor<Occurrence>(predicate: #Predicate { $0.scheduledDay == v }))
    }

    /// Creates any missing occurrences in a date range. Safe to call as often as you like.
    /// They carry the quest's creation time, so a real edit made on another device always wins when combining.
    public func generate(from: Day, through: Day) throws {
        let quests = try all(Quest.self).filter { $0.archivedAt == nil }
        let existing = Set(try all(Occurrence.self).map(\.id))
        let missing = quests.flatMap { q in Self.days(for: q, from: from, through: through).map { (q, $0) } }
            .filter { !existing.contains(OccurrenceID.make(template: $0.0.id, originalDay: $0.1)) }
        guard !missing.isEmpty else { return }
        try write { for (q, d) in missing { context.insert(Occurrence(questID: q.id, day: d, isPriority: q.isPriority, now: q.createdAt)) } }
    }
    private static func days(for q: Quest, from: Day, through: Day) -> [Day] {
        let start = Day(value: q.startDay)!
        guard let r = q.recurrence else { return start >= from && start <= through ? [start] : [] }
        return r.days(from: max(from, start), through: min(through, q.endDay.flatMap(Day.init(value:)) ?? through))
    }

    public func complete(_ id: String) throws {
        try write {
            let o = try occurrence(id), q = try quest(o.questID)
            guard o.status != .completed else { return }
            guard o.day <= today else { throw StoreError.futureCompletion }
            o.statusRaw = OccurrenceStatus.completed.rawValue; o.completedAt = now(); o.updatedAt = now()
            try award(Subject.quest(o.id), q.difficulty.awardKind, title: q.title, day: o.day)
            try settle(day: o.day)
        }
    }
    public func undo(_ id: String) throws {
        try write {
            let o = try occurrence(id)
            guard o.status != .pending else { return }
            o.statusRaw = OccurrenceStatus.pending.rawValue; o.completedAt = nil; o.updatedAt = now()
            try revoke(Subject.quest(o.id)); try settle(day: o.day, undoing: true)
        }
    }
    /// Skipping costs nothing. A completed quest has to be undone first.
    public func skip(_ id: String) throws {
        try write {
            let o = try occurrence(id)
            guard o.status == .pending else { return }
            o.statusRaw = OccurrenceStatus.skipped.rawValue; o.updatedAt = now(); try settle(day: o.day)
        }
    }
    public func reschedule(_ id: String, to day: Day) throws {
        try write {
            let o = try occurrence(id), old = o.day
            guard o.status != .completed, old != day else { return }
            o.scheduledDay = day.value; o.statusRaw = OccurrenceStatus.pending.rawValue; o.updatedAt = now()
            try settle(day: old); try settle(day: day)
        }
    }
    public func setPriority(_ id: String, _ on: Bool) throws {
        try write { let o = try occurrence(id); guard o.isPriority != on else { return }; o.isPriority = on; o.updatedAt = now() }
    }

    /// Grants the daily bonus and weekly target when they are met. Only an undo can take one back:
    /// planning more work after earning a bonus never costs it.
    private func settle(day: Day, undoing: Bool = false) throws {
        let planned = try occurrences(on: day).filter { $0.isPriority && $0.status != .skipped }
        if !planned.isEmpty, planned.allSatisfy({ $0.status == .completed }) {
            try award(Subject.daily(day), .dailyPriorities, title: "All priorities done", day: day)
        } else if undoing { try revoke(Subject.daily(day)) }
        try settleWeek(day, undoing: undoing)
    }
    private func settleWeek(_ day: Day, undoing: Bool = false) throws {
        guard let target = try weeklyTarget(day) else { return }
        if try completedCount(week: day) >= target.quests { try award(Subject.weeklyTarget(day), .weeklyTarget, title: "Weekly target reached", day: day.startOfWeek) }
        else if undoing { try revoke(Subject.weeklyTarget(day)) }
    }
    public func completedCount(week day: Day) throws -> Int {
        let lo = day.startOfWeek.value, hi = day.startOfWeek.adding(days: 6).value, done = OccurrenceStatus.completed.rawValue
        return try context.fetchCount(FetchDescriptor<Occurrence>(predicate: #Predicate { $0.scheduledDay >= lo && $0.scheduledDay <= hi && $0.statusRaw == done }))
    }
    public func weeklyTarget(_ day: Day) throws -> WeeklyTarget? {
        let w = day.startOfWeek.value
        return try context.fetch(FetchDescriptor<WeeklyTarget>(predicate: #Predicate { $0.weekDay == w })).first
    }
    public func setWeeklyTarget(_ quests: Int, week day: Day) throws {
        guard quests >= 3 else { throw StoreError.badTarget }
        try write {
            if let t = try weeklyTarget(day) { t.quests = quests; t.updatedAt = now() } else { context.insert(WeeklyTarget(week: day, quests: quests, now: now())) }
            try context.save(); try settleWeek(day)
        }
    }

    // MARK: Rest days

    public func isRest(_ day: Day) throws -> Bool {
        let v = day.value
        if let r = try context.fetch(FetchDescriptor<RestDay>(predicate: #Predicate { $0.dayValue == v })).first { return r.isRest }
        return try profile.restWeekdays.contains(day.weekday)
    }
    public func setRest(_ day: Day, _ on: Bool) throws {
        try write {
            let v = day.value
            if let r = try context.fetch(FetchDescriptor<RestDay>(predicate: #Predicate { $0.dayValue == v })).first { r.isRest = on; r.updatedAt = now() }
            else { context.insert(RestDay(day: day, isRest: on, now: now())) }
        }
    }
    /// Leaves the settings' edit time alone, so a new device never overrides choices made on another.
    public func finishOnboarding() throws { try write { try profile.onboarded = true } }
    public func updateProfile(_ change: (Profile) -> Void) throws { try write { let p = try profile; change(p); p.updatedAt = now() } }

    // MARK: Quests

    private func clean(_ s: String) throws -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { throw StoreError.emptyTitle }; return t
    }
    @discardableResult public func saveQuest(_ d: QuestDraft, id: UUID? = nil) throws -> UUID {
        let title = try clean(d.title)
        if let e = d.endDay, e < d.day { throw StoreError.badDates }
        return try write {
            let q: Quest
            if let id { q = try quest(id) } else { q = Quest(title: title, startDay: d.day, now: now()); context.insert(q) }
            let old = (q.startDay, q.recurrenceCode, q.endDay)
            q.title = title; q.notes = d.notes; q.difficultyRaw = d.difficulty.rawValue; q.recurrenceCode = d.recurrence?.code
            q.startDay = d.day.value; q.endDay = d.recurrence == nil ? nil : d.endDay?.value; q.startMinute = d.startMinute
            q.durationMinutes = d.startMinute == nil ? nil : d.durationMinutes; q.isPriority = d.isPriority
            q.categoryID = d.categoryID; q.goalID = d.goalID; q.milestoneID = d.goalID == nil ? nil : d.milestoneID; q.updatedAt = now()
            if id != nil {
                let mine = try self.occurrences(of: q.id)
                if old != (q.startDay, q.recurrenceCode, q.endDay) {
                    // The schedule changed: unfinished plans follow the new one, history stays put.
                    if q.recurrenceCode == nil, old.1 == nil, let o = mine.first(where: { $0.status != .completed }) {
                        o.scheduledDay = q.startDay; o.statusRaw = OccurrenceStatus.pending.rawValue; o.updatedAt = now()
                        q.startDay = o.originalDay   // keeps the occurrence's identity
                    } else {
                        for o in mine where o.status == .pending && o.scheduledDay >= today.value {
                            if !Self.days(for: q, from: Day(value: o.originalDay)!, through: Day(value: o.originalDay)!).isEmpty { continue }
                            context.delete(o)
                        }
                    }
                }
                for o in mine where !o.isDeleted && o.status == .pending && o.scheduledDay >= today.value { o.isPriority = d.isPriority; o.updatedAt = now() }
            } else if d.recurrence == nil {
                context.insert(Occurrence(questID: q.id, day: d.day, isPriority: d.isPriority, now: now()))
            }
            return q.id
        }
    }
    public func occurrences(of questID: UUID) throws -> [Occurrence] {
        try context.fetch(FetchDescriptor<Occurrence>(predicate: #Predicate { $0.questID == questID }, sortBy: [SortDescriptor(\.scheduledDay)]))
    }
    /// Stops a quest and clears what was still planned. Completed history and XP stay.
    public func archiveQuest(_ id: UUID) throws {
        try write {
            let q = try quest(id); q.archivedAt = now(); q.updatedAt = now()
            for o in try occurrences(of: id) where o.status == .pending { context.delete(o) }
        }
    }

    // MARK: Goals and milestones

    private func goal(_ id: UUID) throws -> Goal {
        guard let g = try context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.id == id })).first else { throw StoreError.missing }; return g
    }
    private func milestone(_ id: UUID) throws -> Milestone {
        guard let m = try context.fetch(FetchDescriptor<Milestone>(predicate: #Predicate { $0.id == id })).first else { throw StoreError.missing }; return m
    }
    @discardableResult public func saveGoal(_ d: GoalDraft, id: UUID? = nil) throws -> UUID {
        let title = try clean(d.title)
        if let t = d.target, t < d.start { throw StoreError.badDates }
        if let t = d.metricTarget, t == (d.metricStart ?? 0) { throw StoreError.badMetric }
        return try write {
            let g: Goal
            if let id { g = try goal(id) } else { g = Goal(title: title, startDay: d.start, now: now()); context.insert(g) }
            g.title = title; g.notes = d.notes; g.unit = d.unit; g.categoryID = d.categoryID
            g.metricTarget = d.metricTarget; g.metricStart = d.metricTarget == nil ? nil : d.metricStart ?? 0
            g.metricCurrent = d.metricTarget == nil ? nil : d.metricCurrent ?? d.metricStart ?? 0
            g.startDay = d.start.value; g.targetDay = d.target?.value; g.isMajor = d.isMajor; g.updatedAt = now()
            try logMetric(g); return g.id
        }
    }
    public func setMetric(_ id: UUID, _ value: Double) throws { try write { let g = try goal(id); guard g.metricTarget != nil else { return }; g.metricCurrent = value; g.updatedAt = now(); try logMetric(g) } }
    /// Keeps one value a day, so a goal can show how its number has moved.
    private func logMetric(_ g: Goal) throws {
        guard g.metricTarget != nil, let v = g.metricCurrent else { return }
        let p = MetricPoint(goalID: g.id, day: today, value: v, now: now()), id = p.id
        if let old = try context.fetch(FetchDescriptor<MetricPoint>(predicate: #Predicate { $0.id == id })).first { old.value = v; old.updatedAt = now() } else { context.insert(p) }
    }
    /// You confirm a goal yourself. Reaching the number offers it, and never awards it a second time.
    public func setGoalCompleted(_ id: UUID, _ on: Bool) throws {
        try write {
            let g = try goal(id); g.statusRaw = (on ? ItemStatus.completed : .active).rawValue; g.completedAt = on ? g.completedAt ?? now() : nil; g.updatedAt = now()
            if on { if g.isMajor { try award(Subject.goal(id), .goal, title: g.title, day: today) } } else { try revoke(Subject.goal(id)) }
        }
    }
    public func setGoalArchived(_ id: UUID, _ on: Bool) throws {
        try write { let g = try goal(id); g.statusRaw = (on ? ItemStatus.archived : g.completedAt == nil ? .active : .completed).rawValue; g.updatedAt = now() }
    }
    @discardableResult public func saveMilestone(goalID: UUID, id: UUID? = nil, title: String, criteria: String, target: Day?, earnsXP: Bool) throws -> UUID {
        let title = try clean(title)
        return try write {
            let m: Milestone
            if let id { m = try milestone(id) } else {
                _ = try goal(goalID); m = Milestone(goalID: goalID, title: title, order: try milestones(goalID).count, now: now()); context.insert(m)
            }
            m.title = title; m.criteria = criteria; m.targetDay = target?.value; m.earnsXP = earnsXP; m.updatedAt = now(); return m.id
        }
    }
    public func milestones(_ goalID: UUID) throws -> [Milestone] {
        try context.fetch(FetchDescriptor<Milestone>(predicate: #Predicate { $0.goalID == goalID }, sortBy: [SortDescriptor(\.order), SortDescriptor(\.createdAt)]))
    }
    public func setMilestoneCompleted(_ id: UUID, _ on: Bool) throws {
        try write {
            let m = try milestone(id); m.completedAt = on ? m.completedAt ?? now() : nil; m.updatedAt = now()
            if on { if m.earnsXP { try award(Subject.milestone(id), .milestone, title: m.title, day: today) } } else { try revoke(Subject.milestone(id)) }
        }
    }
    /// Deleting a finished milestone keeps its XP: the work happened.
    public func deleteMilestone(_ id: UUID) throws {
        try write { let m = try milestone(id); context.delete(m); context.insert(Tombstone(id: id.uuidString, deletedAt: now())) }
    }
    @discardableResult public func saveCategory(id: UUID? = nil, name: String, color: String) throws -> UUID {
        let name = try clean(name)
        return try write {
            let cats = try all(GoalCategory.self)
            if let id { guard let c = cats.first(where: { $0.id == id }) else { throw StoreError.missing }; c.name = name; c.color = color; c.updatedAt = now(); return id }
            let c = GoalCategory(name: name, color: color, order: cats.count, now: now()); context.insert(c); return c.id
        }
    }
    public func archiveCategory(_ id: UUID) throws {
        try write { guard let c = try all(GoalCategory.self).first(where: { $0.id == id }) else { throw StoreError.missing }; c.archivedAt = now(); c.updatedAt = now() }
    }

    // MARK: Reflections and reminders

    public func reflection(_ day: Day, weekly: Bool) throws -> Reflection? {
        let key = Reflection.key(day: day, isWeekly: weekly)
        return try context.fetch(FetchDescriptor<Reflection>(predicate: #Predicate { $0.id == key })).first
    }
    public func saveReflection(_ day: Day, weekly: Bool, wentWell: String, obstacles: String, next: String) throws {
        try write {
            let r = try reflection(day, weekly: weekly) ?? { let r = Reflection(day: day, isWeekly: weekly, now: now()); context.insert(r); return r }()
            r.wentWell = wentWell; r.obstacles = obstacles; r.next = next; r.updatedAt = now()
            if weekly, !r.isEmpty { try award(Subject.weeklyReflection(day), .weeklyReflection, title: "Weekly reflection", day: day.startOfWeek) }
        }
    }
    public func saveReminder(_ r: Reminder) throws { try write { if r.modelContext == nil { context.insert(r) }; r.updatedAt = now() } }
    public func deleteReminder(_ r: Reminder) throws { try write { context.insert(Tombstone(id: r.id.uuidString, deletedAt: now())); context.delete(r) } }
}
