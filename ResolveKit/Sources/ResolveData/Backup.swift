import Foundation
import ResolveDomain
import SwiftData

/// The export format. Documented in docs/BACKUP_FORMAT.md; change `currentVersion` whenever a field changes meaning.
public struct Backup: Codable, Equatable, Sendable {
    public static let formatName = "resolve-backup", currentVersion = 2
    public var format = Backup.formatName
    public var version = Backup.currentVersion
    public var exportedAt: Date
    public var profile: ProfileR?
    public var categories: [CategoryR] = [], goals: [GoalR] = [], milestones: [MilestoneR] = [], quests: [QuestR] = [], occurrences: [OccurrenceR] = []
    public var ledger: [LedgerLine] = [], ranks: [RankR] = [], restDays: [RestR] = [], targets: [TargetR] = []
    public var reflections: [ReflectionR] = [], reminders: [ReminderR] = [], tombstones: [TombR] = []
    /// Added in version 2. Missing from older files.
    public var metricPoints: [PointR]? = []

    public struct ProfileR: Codable, Equatable, Sendable { var ownerID: UUID, restWeekdays: [Int], quietStart, quietEnd: Int, onboarded: Bool, createdAt, updatedAt: Date }
    public struct CategoryR: Codable, Equatable, Sendable { var id: UUID, name, color: String, order: Int, archivedAt: Date?, updatedAt: Date }
    public struct GoalR: Codable, Equatable, Sendable {
        var id: UUID, categoryID: UUID?, title, notes, unit: String, metricStart, metricCurrent, metricTarget: Double?, start: Day, target: Day?
        var isMajor: Bool, status: ItemStatus, completedAt: Date?, createdAt, updatedAt: Date
    }
    public struct MilestoneR: Codable, Equatable, Sendable { var id, goalID: UUID, title, criteria: String, target: Day?, earnsXP: Bool, order: Int, completedAt: Date?, createdAt, updatedAt: Date }
    public struct QuestR: Codable, Equatable, Sendable {
        var id: UUID, goalID, milestoneID, categoryID: UUID?, title, notes: String, difficulty: Difficulty, recurrence: String?, start: Day, end: Day?
        var startMinute, durationMinutes: Int?, isPriority: Bool, archivedAt: Date?, createdAt, updatedAt: Date
    }
    public struct OccurrenceR: Codable, Equatable, Sendable { var id: String, questID: UUID, original, scheduled: Day, status: OccurrenceStatus, isPriority: Bool, completedAt: Date?, updatedAt: Date }
    public struct RankR: Codable, Equatable, Sendable { var index: Int, reachedAt: Date, trigger: String, corrected: Bool }
    public struct RestR: Codable, Equatable, Sendable { var day: Day, isRest: Bool, updatedAt: Date }
    public struct TargetR: Codable, Equatable, Sendable { var week: Day, quests: Int, updatedAt: Date }
    public struct ReflectionR: Codable, Equatable, Sendable { var id: String, isWeekly: Bool, day: Day, wentWell, obstacles, next: String, updatedAt: Date }
    public struct ReminderR: Codable, Equatable, Sendable { var id: UUID, title, body: String, minute: Int, weekdays: [Int], monthDay: Int?, enabled: Bool, updatedAt: Date }
    public struct TombR: Codable, Equatable, Sendable { var id: String, deletedAt: Date }
    public struct PointR: Codable, Equatable, Sendable { var id: String, goalID: UUID, day: Day, value: Double, updatedAt: Date }
}

public enum BackupError: LocalizedError, Equatable {
    case notABackup, newerVersion(Int), damaged(String)
    public var errorDescription: String? {
        switch self {
        case .notABackup: "This file isn't a Resolve backup. Nothing was changed."
        case .newerVersion(let v): "This backup was made by a newer version of Resolve (format \(v)). Update the app, then try again. Nothing was changed."
        case .damaged(let why): "This backup is damaged: \(why). Nothing was changed."
        }
    }
}

extension Backup {
    public func encoded() throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .prettyPrinted]
        // Plain seconds keep full precision, so a round trip never changes which edit is newest.
        e.dateEncodingStrategy = .secondsSince1970
        return try e.encode(self)
    }
    /// Reads and fully checks a file before anything touches saved data.
    public static func decode(_ data: Data) throws -> Backup {
        struct Header: Decodable { var format: String, version: Int }
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
        guard let h = try? d.decode(Header.self, from: data), h.format == formatName else { throw BackupError.notABackup }
        guard h.version <= currentVersion else { throw BackupError.newerVersion(h.version) }
        let b: Backup
        do { var x = try d.decode(Backup.self, from: data); x.metricPoints = x.metricPoints ?? []; x.version = currentVersion; b = x } catch { throw BackupError.damaged("some entries can't be read") }
        try b.validate(); return b
    }
    func validate() throws {
        func unique<T: Hashable>(_ ids: [T], _ name: String) throws { if Set(ids).count != ids.count { throw BackupError.damaged("duplicate \(name)") } }
        try unique(categories.map(\.id), "categories"); try unique(goals.map(\.id), "goals"); try unique(milestones.map(\.id), "milestones"); try unique(quests.map(\.id), "quests")
        try unique(occurrences.map(\.id), "quest dates"); try unique(ledger.map(\.key), "XP entries"); try unique(ranks.map(\.index), "ranks"); try unique(restDays.map(\.day), "rest days")
        try unique(targets.map(\.week), "weekly targets"); try unique(reflections.map(\.id), "reflections"); try unique(reminders.map(\.id), "reminders"); try unique(tombstones.map(\.id), "deletions")
        try unique((metricPoints ?? []).map(\.id), "goal history")
        let questIDs = Set(quests.map(\.id))
        for o in occurrences where !questIDs.contains(o.questID) || o.id != OccurrenceID.make(template: o.questID, originalDay: o.original) { throw BackupError.damaged("a quest date has no quest") }
        for q in quests where q.recurrence.map({ Recurrence(code: $0) == nil }) ?? false { throw BackupError.damaged("a repeat rule can't be read") }
        for m in quests.compactMap(\.startMinute) + reminders.map(\.minute) where !(0..<1_440).contains(m) { throw BackupError.damaged("a time is out of range") }
        for l in ledger {
            guard l.key == LedgerLine.key(subject: l.subject, cycle: l.cycle, isReversal: l.isReversal), l.cycle >= 0, l.isReversal ? l.delta <= 0 : l.delta >= 0 else { throw BackupError.damaged("an XP entry doesn't add up") }
        }
        for r in ranks where Rank(index: r.index) == nil { throw BackupError.damaged("an unknown rank") }
    }

    /// Combines two sets of data. The result is the same whichever device does it.
    public static func merge(_ a: Backup, _ b: Backup) -> Backup {
        // Newest edit wins. An exact tie is settled by content, so both devices still agree.
        func newest<T: Codable, K: Hashable>(_ x: [T], _ y: [T], _ key: (T) -> K, _ date: (T) -> Date) -> [T] {
            func text(_ t: T) -> String { let e = JSONEncoder(); e.outputFormatting = .sortedKeys; return (try? e.encode(t)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
            return Array(Dictionary((x + y).map { (key($0), $0) }) { p, q in
                date(p) != date(q) ? (date(p) > date(q) ? p : q) : (text(p) >= text(q) ? p : q)
            }.values)
        }
        var m = Backup(exportedAt: max(a.exportedAt, b.exportedAt))
        m.tombstones = newest(a.tombstones, b.tombstones, \.id, \.deletedAt).sorted { $0.id < $1.id }
        let dead = Dictionary(uniqueKeysWithValues: m.tombstones.map { ($0.id, $0.deletedAt) })
        func alive(_ id: String, _ d: Date) -> Bool { dead[id].map { d > $0 } ?? true }
        m.profile = newest([a.profile].compactMap(\.self), [b.profile].compactMap(\.self), { _ in 0 }, \.updatedAt).first
        m.profile?.onboarded = a.profile?.onboarded == true || b.profile?.onboarded == true
        m.categories = newest(a.categories, b.categories, \.id, \.updatedAt).sorted { ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString) }
        m.goals = newest(a.goals, b.goals, \.id, \.updatedAt).sorted { $0.id.uuidString < $1.id.uuidString }
        m.milestones = newest(a.milestones, b.milestones, \.id, \.updatedAt).filter { alive($0.id.uuidString, $0.updatedAt) }.sorted { $0.id.uuidString < $1.id.uuidString }
        m.quests = newest(a.quests, b.quests, \.id, \.updatedAt).sorted { $0.id.uuidString < $1.id.uuidString }
        m.restDays = newest(a.restDays, b.restDays, \.day, \.updatedAt).sorted { $0.day < $1.day }
        m.targets = newest(a.targets, b.targets, \.week, \.updatedAt).sorted { $0.week < $1.week }
        m.reflections = newest(a.reflections, b.reflections, \.id, \.updatedAt).sorted { $0.id < $1.id }
        m.reminders = newest(a.reminders, b.reminders, \.id, \.updatedAt).filter { alive($0.id.uuidString, $0.updatedAt) }.sorted { $0.id.uuidString < $1.id.uuidString }
        m.metricPoints = newest(a.metricPoints ?? [], b.metricPoints ?? [], \.id, \.updatedAt).sorted { $0.id < $1.id }
        m.ledger = Ledger.merge(a.ledger, b.ledger)
        // The ledger decides what counts as done, so XP and check marks can never disagree.
        let chains = Dictionary(grouping: m.ledger, by: \.subject), archived = Set(m.quests.filter { $0.archivedAt != nil }.map(\.id))
        m.occurrences = newest(a.occurrences, b.occurrences, \.id, \.updatedAt).compactMap { o in
            var o = o; let chain = chains[Subject.quest(o.id)] ?? []
            if Ledger.isAwarded(chain) { o.status = .completed; o.completedAt = o.completedAt ?? chain.last?.createdAt }
            else if o.status == .completed { o.status = .pending; o.completedAt = nil }
            return o.status == .pending && archived.contains(o.questID) ? nil : o
        }.sorted { $0.id < $1.id }
        m.ranks = Dictionary((a.ranks + b.ranks).map { ($0.index, $0) }) { ($0.reachedAt, $0.trigger) <= ($1.reachedAt, $1.trigger) ? $0 : $1 }.values.sorted { $0.index < $1.index }
        return m
    }
}

extension ResolveStore {
    public func backup() throws -> Backup {
        func d(_ v: Int) -> Day { Day(value: v)! }
        let p = try profile
        var b = Backup(exportedAt: now())
        b.profile = .init(ownerID: p.ownerID, restWeekdays: p.restWeekdays, quietStart: p.quietStart, quietEnd: p.quietEnd, onboarded: p.onboarded, createdAt: p.createdAt, updatedAt: p.updatedAt)
        b.categories = try all(GoalCategory.self).map { .init(id: $0.id, name: $0.name, color: $0.color, order: $0.order, archivedAt: $0.archivedAt, updatedAt: $0.updatedAt) }
        b.goals = try all(Goal.self).map { .init(id: $0.id, categoryID: $0.categoryID, title: $0.title, notes: $0.notes, unit: $0.unit, metricStart: $0.metricStart, metricCurrent: $0.metricCurrent, metricTarget: $0.metricTarget,
            start: d($0.startDay), target: $0.targetDay.map(d), isMajor: $0.isMajor, status: $0.status, completedAt: $0.completedAt, createdAt: $0.createdAt, updatedAt: $0.updatedAt) }
        b.milestones = try all(Milestone.self).map { .init(id: $0.id, goalID: $0.goalID, title: $0.title, criteria: $0.criteria, target: $0.targetDay.map(d), earnsXP: $0.earnsXP, order: $0.order, completedAt: $0.completedAt, createdAt: $0.createdAt, updatedAt: $0.updatedAt) }
        b.quests = try all(Quest.self).map { .init(id: $0.id, goalID: $0.goalID, milestoneID: $0.milestoneID, categoryID: $0.categoryID, title: $0.title, notes: $0.notes, difficulty: $0.difficulty, recurrence: $0.recurrenceCode,
            start: d($0.startDay), end: $0.endDay.map(d), startMinute: $0.startMinute, durationMinutes: $0.durationMinutes, isPriority: $0.isPriority, archivedAt: $0.archivedAt, createdAt: $0.createdAt, updatedAt: $0.updatedAt) }
        b.occurrences = try all(Occurrence.self).map { .init(id: $0.id, questID: $0.questID, original: d($0.originalDay), scheduled: d($0.scheduledDay), status: $0.status, isPriority: $0.isPriority, completedAt: $0.completedAt, updatedAt: $0.updatedAt) }
        b.ledger = try ledger()
        b.ranks = try all(RankRecord.self).map { .init(index: $0.index, reachedAt: $0.reachedAt, trigger: $0.triggerKey, corrected: $0.corrected) }
        b.restDays = try all(RestDay.self).map { .init(day: d($0.dayValue), isRest: $0.isRest, updatedAt: $0.updatedAt) }
        b.targets = try all(WeeklyTarget.self).map { .init(week: d($0.weekDay), quests: $0.quests, updatedAt: $0.updatedAt) }
        b.reflections = try all(Reflection.self).map { .init(id: $0.id, isWeekly: $0.isWeekly, day: d($0.dayValue), wentWell: $0.wentWell, obstacles: $0.obstacles, next: $0.next, updatedAt: $0.updatedAt) }
        b.reminders = try all(Reminder.self).map { .init(id: $0.id, title: $0.title, body: $0.body, minute: $0.minute, weekdays: $0.weekdays, monthDay: $0.monthDay, enabled: $0.enabled, updatedAt: $0.updatedAt) }
        b.tombstones = try all(Tombstone.self).map { .init(id: $0.id, deletedAt: $0.deletedAt) }
        b.metricPoints = try all(MetricPoint.self).map { .init(id: $0.id, goalID: $0.goalID, day: d($0.dayValue), value: $0.value, updatedAt: $0.updatedAt) }
        return b
    }

    public enum ImportMode: Sendable { case merge, replace }

    /// Checks the file, then applies it as one change. A failure leaves everything as it was.
    public func restore(_ data: Data, mode: ImportMode) throws {
        let incoming = try Backup.decode(data)
        let result = mode == .merge ? Backup.merge(try backup(), incoming) : incoming
        try result.validate()
        try eraseAndInsert(result)
    }
    public func eraseAll() throws { try eraseAndInsert(Backup(exportedAt: now())) }

    private func eraseAndInsert(_ b: Backup) throws {
        try write {
            @MainActor func wipe<T: PersistentModel>(_: T.Type) throws { for x in try all(T.self) { context.delete(x) } }
            try wipe(Profile.self); try wipe(GoalCategory.self); try wipe(Goal.self); try wipe(Milestone.self); try wipe(Quest.self); try wipe(Occurrence.self); try wipe(LedgerRow.self)
            try wipe(RankRecord.self); try wipe(RestDay.self); try wipe(WeeklyTarget.self); try wipe(Reflection.self); try wipe(Reminder.self); try wipe(Tombstone.self); try wipe(MetricPoint.self)
            let p = Profile(now: now())
            if let r = b.profile { p.ownerID = r.ownerID; p.restWeekdays = r.restWeekdays; p.quietStart = r.quietStart; p.quietEnd = r.quietEnd; p.onboarded = r.onboarded; p.createdAt = r.createdAt; p.updatedAt = r.updatedAt }
            context.insert(p)
            for r in b.categories { let m = GoalCategory(id: r.id, name: r.name, color: r.color, order: r.order, now: r.updatedAt); m.archivedAt = r.archivedAt; context.insert(m) }
            for r in b.goals {
                let m = Goal(id: r.id, title: r.title, startDay: r.start, now: r.createdAt); m.categoryID = r.categoryID; m.notes = r.notes; m.unit = r.unit; m.metricStart = r.metricStart; m.metricCurrent = r.metricCurrent
                m.metricTarget = r.metricTarget; m.targetDay = r.target?.value; m.isMajor = r.isMajor; m.statusRaw = r.status.rawValue; m.completedAt = r.completedAt; m.updatedAt = r.updatedAt; context.insert(m)
            }
            for r in b.milestones { let m = Milestone(id: r.id, goalID: r.goalID, title: r.title, order: r.order, now: r.createdAt); m.criteria = r.criteria; m.targetDay = r.target?.value; m.earnsXP = r.earnsXP; m.completedAt = r.completedAt; m.updatedAt = r.updatedAt; context.insert(m) }
            for r in b.quests {
                let m = Quest(id: r.id, title: r.title, startDay: r.start, now: r.createdAt); m.goalID = r.goalID; m.milestoneID = r.milestoneID; m.categoryID = r.categoryID; m.notes = r.notes; m.difficultyRaw = r.difficulty.rawValue
                m.recurrenceCode = r.recurrence; m.endDay = r.end?.value; m.startMinute = r.startMinute; m.durationMinutes = r.durationMinutes; m.isPriority = r.isPriority; m.archivedAt = r.archivedAt; m.updatedAt = r.updatedAt; context.insert(m)
            }
            for r in b.occurrences { let m = Occurrence(questID: r.questID, day: r.original, isPriority: r.isPriority, now: r.updatedAt); m.scheduledDay = r.scheduled.value; m.statusRaw = r.status.rawValue; m.completedAt = r.completedAt; context.insert(m) }
            for l in b.ledger { context.insert(LedgerRow(l)) }
            for r in b.ranks { let m = RankRecord(index: r.index, reachedAt: r.reachedAt, triggerKey: r.trigger); m.corrected = r.corrected; context.insert(m) }
            for r in b.restDays { context.insert(RestDay(day: r.day, isRest: r.isRest, now: r.updatedAt)) }
            for r in b.targets { context.insert(WeeklyTarget(week: r.week, quests: r.quests, now: r.updatedAt)) }
            for r in b.reflections { let m = Reflection(day: r.day, isWeekly: r.isWeekly, now: r.updatedAt); m.wentWell = r.wentWell; m.obstacles = r.obstacles; m.next = r.next; context.insert(m) }
            for r in b.reminders { let m = Reminder(id: r.id, title: r.title, body: r.body, minute: r.minute, weekdays: r.weekdays, monthDay: r.monthDay, now: r.updatedAt); m.enabled = r.enabled; context.insert(m) }
            for r in b.tombstones { context.insert(Tombstone(id: r.id, deletedAt: r.deletedAt)) }
            for r in b.metricPoints ?? [] { context.insert(MetricPoint(goalID: r.goalID, day: r.day, value: r.value, now: r.updatedAt)) }
            if let last = b.ledger.last { try recordRanks(trigger: last.key); rankUp = nil }
        }
    }
}
