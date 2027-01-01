import Foundation
import ResolveDomain
import SwiftData

// Plain values for the interface. Views never hold database rows, so an import or delete can't leave one dangling.

public struct QuestItem: Identifiable, Hashable, Sendable {
    public var id: String, questID: UUID
    public var title, notes: String
    public var category: String?, color: String
    public var goal: String?, milestone: String?
    public var difficulty: Difficulty, xp: Int
    public var day: Day, originalDay: Day
    public var minute: Int?, duration: Int?
    public var recurrence: Recurrence?
    public var isPriority: Bool
    public var status: OccurrenceStatus
    public var isDone: Bool { status == .completed }
    public var wasMoved: Bool { day != originalDay }
}
public struct MilestoneItem: Identifiable, Hashable, Sendable { public var id: UUID, title, criteria: String, target: Day?, earnsXP, isDone: Bool }
public struct GoalItem: Identifiable, Equatable, Sendable {
    public var id: UUID, title, notes: String, category: String?, color: String, start: Day, target: Day?
    public var isMajor: Bool, status: ItemStatus, isCompleted: Bool, progress: GoalProgress, milestones: [MilestoneItem]
}
public struct CategoryItem: Identifiable, Hashable, Sendable { public var id: UUID, name, color: String }
public struct RankReached: Identifiable, Hashable, Sendable { public var rank: Rank, at: Date, corrected: Bool; public var id: Int { rank.index } }
public struct WeekStat: Identifiable, Equatable, Sendable { public var week: Day, completed, eligible, xp: Int; public var id: Day { week } }
public struct CategoryStat: Identifiable, Equatable, Sendable { public var name, color: String, completed: Int; public var id: String { name } }

extension ResolveStore {
    public func categories() throws -> [CategoryItem] {
        try all(GoalCategory.self).filter { $0.archivedAt == nil }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }.map { CategoryItem(id: $0.id, name: $0.name, color: $0.color) }
    }
    public func items(from: Day, through: Day) throws -> [QuestItem] {
        let lo = from.value, hi = through.value
        return try items(context.fetch(FetchDescriptor<Occurrence>(predicate: #Predicate { $0.scheduledDay >= lo && $0.scheduledDay <= hi })))
    }
    public func item(_ id: String) throws -> QuestItem? { try items(context.fetch(FetchDescriptor<Occurrence>(predicate: #Predicate { $0.id == id }))).first }
    public func history(of quest: UUID) throws -> [QuestItem] { try items(occurrences(of: quest)).filter { $0.status != .pending }.sorted { $0.day > $1.day } }
    /// Unfinished one-time quests from earlier days. Missed routines are simply past.
    public func carriedOver() throws -> [QuestItem] {
        let t = today.value, p = OccurrenceStatus.pending.rawValue
        return try items(context.fetch(FetchDescriptor<Occurrence>(predicate: #Predicate { $0.scheduledDay < t && $0.statusRaw == p }))).filter { $0.recurrence == nil }
    }
    private func items(_ rows: [Occurrence]) throws -> [QuestItem] {
        guard !rows.isEmpty else { return [] }
        let quests = Dictionary(uniqueKeysWithValues: try all(Quest.self).map { ($0.id, $0) }), cats = Dictionary(uniqueKeysWithValues: try all(GoalCategory.self).map { ($0.id, $0) })
        let goals = Dictionary(uniqueKeysWithValues: try all(Goal.self).map { ($0.id, $0) }), stones = Dictionary(uniqueKeysWithValues: try all(Milestone.self).map { ($0.id, $0.title) })
        return rows.compactMap { o in
            guard let q = quests[o.questID] else { return nil }
            let g = q.goalID.flatMap { goals[$0] }, c = (q.categoryID ?? g?.categoryID).flatMap { cats[$0] }
            return QuestItem(id: o.id, questID: q.id, title: q.title, notes: q.notes, category: c?.name, color: c?.color ?? "gray", goal: g?.title, milestone: q.milestoneID.flatMap { stones[$0] },
                             difficulty: q.difficulty, xp: rewards.xp(for: q.difficulty.awardKind), day: o.day, originalDay: Day(value: o.originalDay)!, minute: q.startMinute, duration: q.durationMinutes,
                             recurrence: q.recurrence, isPriority: o.isPriority, status: o.status)
        }.sorted { ($0.day, $0.minute ?? 1_440, $0.isPriority ? 0 : 1, $0.title, $0.id) < ($1.day, $1.minute ?? 1_440, $1.isPriority ? 0 : 1, $1.title, $1.id) }
    }
    public func goals() throws -> [GoalItem] {
        let cats = Dictionary(uniqueKeysWithValues: try all(GoalCategory.self).map { ($0.id, $0) }), stones = Dictionary(grouping: try all(Milestone.self), by: \.goalID)
        return try all(Goal.self).sorted { ($0.targetDay ?? .max, $0.createdAt) < ($1.targetDay ?? .max, $1.createdAt) }.map { g in
            let m = (stones[g.id] ?? []).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }, c = g.categoryID.flatMap { cats[$0] }
            return GoalItem(id: g.id, title: g.title, notes: g.notes, category: c?.name, color: c?.color ?? "gray", start: Day(value: g.startDay)!, target: g.targetDay.flatMap(Day.init(value:)), isMajor: g.isMajor,
                            status: g.status, isCompleted: g.completedAt != nil, progress: .of(g, milestones: m),
                            milestones: m.map { MilestoneItem(id: $0.id, title: $0.title, criteria: $0.criteria, target: $0.targetDay.flatMap(Day.init(value:)), earnsXP: $0.earnsXP, isDone: $0.completedAt != nil) })
        }
    }
    public func goalDraft(_ id: UUID) throws -> GoalDraft? { try all(Goal.self).first { $0.id == id }.map(GoalDraft.init) }
    /// Uses the planned date, so editing a moved quest starts from where it is now.
    public func questDraft(_ item: QuestItem) throws -> QuestDraft? {
        guard let q = try all(Quest.self).first(where: { $0.id == item.questID }) else { return nil }
        var d = QuestDraft(q); if d.recurrence == nil { d.day = item.day }; d.isPriority = item.isPriority; return d
    }
    public func rankHistory() throws -> [RankReached] { try all(RankRecord.self).compactMap { r in Rank(index: r.index).map { RankReached(rank: $0, at: r.reachedAt, corrected: r.corrected) } }.sorted { $0.rank > $1.rank } }

    /// Awards and corrections, newest first.
    public func recentLedger(limit: Int? = nil) throws -> [LedgerLine] {
        var f = FetchDescriptor<LedgerRow>(sortBy: [SortDescriptor(\.createdAt, order: .reverse), SortDescriptor(\.key, order: .reverse)]); f.fetchLimit = limit
        return try context.fetch(f).map(\.line)
    }

    /// Consistency counts planned quests that were due and not skipped. Rest days are left out unless something was done on
    /// them, moved quests count on their new day, and today's unfinished quests don't count yet.
    public func weekStats(last n: Int) throws -> [WeekStat] {
        let first = today.startOfWeek.adding(days: -7 * (n - 1))
        let rows = try items(from: first, through: today), lines = try ledger(), reversed = Set(lines.compactMap(\.reversedKey))
        let rest = Set(try (0...first.days(until: today)).map(first.adding(days:)).filter(isRest))
        return (0..<n).map { i in
            let w = first.adding(days: 7 * i), mine = rows.filter { $0.day.startOfWeek == w }, done = mine.filter(\.isDone).count
            let open = mine.filter { $0.status == .pending && $0.day < today && !rest.contains($0.day) }.count
            return WeekStat(week: w, completed: done, eligible: done + open, xp: lines.filter { !$0.isReversal && !reversed.contains($0.key) && $0.day.startOfWeek == w }.reduce(0) { $0 + $1.delta })
        }
    }
    public func categoryStats(from: Day) throws -> [CategoryStat] {
        Dictionary(grouping: try items(from: from, through: today).filter(\.isDone), by: { $0.category ?? "No category" })
            .map { CategoryStat(name: $0.key, color: $0.value[0].color, completed: $0.value.count) }.sorted { ($1.completed, $0.name) < ($0.completed, $1.name) }
    }
}
