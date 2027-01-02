import Foundation
import ResolveDomain
import SwiftData

// Numbers behind the charts. The same rules as web/core.js.

public struct MetricValue: Identifiable, Equatable, Sendable { public var day: Day, value: Double; public var id: Int { day.value } }
public struct XPSource: Identifiable, Equatable, Sendable {
    public var name: String, color: String, xp: Int
    public var id: String { name }
    public init(name: String, color: String, xp: Int) { self.name = name; self.color = color; self.xp = xp }
}
public struct TierForecast: Equatable, Sendable { public var tier: Tier, weeks: Int }
public enum RoutineMark: String, Sendable { case none, done, skipped, missed, open }
public struct RoutineRow: Identifiable, Equatable, Sendable { public var id: UUID, title: String, marks: [RoutineMark] }

extension ResolveStore {
    /// A goal's number over time: where it started, each day it changed, and where it is today.
    public func metricHistory(_ goal: GoalItem) throws -> [MetricValue] {
        guard case .metric(let current, let start, _, _) = goal.progress else { return [] }
        let id = goal.id, lo = goal.start.value, hi = today.value
        var rows = try context.fetch(FetchDescriptor<MetricPoint>(predicate: #Predicate { $0.goalID == id && $0.dayValue > lo && $0.dayValue <= hi }, sortBy: [SortDescriptor(\.dayValue)])).map { MetricValue(day: Day(value: $0.dayValue)!, value: $0.value) }
        if goal.start < today, rows.last?.day != today { rows.append(.init(day: today, value: current)) }
        return [.init(day: goal.start, value: goal.start < today ? start : current)] + rows
    }
    private func bucket(_ n: Int, _ rows: some Sequence<(Day, Int)>) -> [Int] {
        let first = today.startOfWeek.adding(days: -7 * (n - 1)); var out = Array(repeating: 0, count: n)
        for (d, v) in rows where d >= first && d <= today { out[first.days(until: d) / 7] += v }
        return out
    }
    /// Quests finished for a goal in each of the last n weeks.
    public func goalWork(_ goal: UUID, weeks n: Int) throws -> [Int] {
        let ids = Set(try all(Quest.self).filter { $0.goalID == goal }.map(\.id))
        return bucket(n, try all(Occurrence.self).filter { $0.status == .completed && ids.contains($0.questID) }.map { ($0.day, 1) })
    }
    /// The next planned day of each unfinished quest for a goal.
    public func upcoming(_ goal: UUID) throws -> [QuestItem] {
        let ids = Set(try all(Quest.self).filter { $0.goalID == goal }.map(\.id)); var seen = Set<UUID>()
        return try items(from: today, through: today.adding(days: 42)).filter { $0.status == .pending && ids.contains($0.questID) && seen.insert($0.questID).inserted }
    }
    private func earned() throws -> [LedgerLine] { let l = try ledger(), gone = Set(l.compactMap(\.reversedKey)); return l.filter { !$0.isReversal && !gone.contains($0.key) } }
    public func weeklyXP(_ n: Int) throws -> [Int] { bucket(n, try earned().map { ($0.day, $0.delta) }) }
    /// Weeks to the next tier at the pace of the last four weeks. Nil without two weeks of history or any recent XP.
    public func forecast() throws -> TierForecast? {
        let lines = try earned(); guard let tier = Tier(rawValue: standing.rank.tier.rawValue + 1), let first = lines.map(\.day).min() else { return nil }
        let age = first.days(until: today) + 1; guard age >= 14 else { return nil }
        let span = min(28, age), from = today.adding(days: 1 - span), xp = lines.filter { $0.day >= from && $0.day <= today }.reduce(0) { $0 + $1.delta }; guard xp > 0 else { return nil }
        return .init(tier: tier, weeks: max(1, Int((Double(ladder.tierStarts[tier.rawValue] - standing.xp) / (Double(xp) / Double(span) * 7)).rounded(.up))))
    }
    /// All XP, grouped by the part of life it came from.
    public func xpSources() throws -> [XPSource] {
        let q = Dictionary(uniqueKeysWithValues: try all(Quest.self).map { ($0.id, $0) }), g = Dictionary(uniqueKeysWithValues: try all(Goal.self).map { ($0.id, $0) }), m = Dictionary(uniqueKeysWithValues: try all(Milestone.self).map { ($0.id, $0.goalID) }), c = Dictionary(uniqueKeysWithValues: try all(GoalCategory.self).map { ($0.id, $0) })
        var out: [String: XPSource] = [:]
        for l in try earned() {
            let parts = l.subject.split(separator: ":", maxSplits: 1), kind = parts[0], key = parts.count > 1 ? UUID(uuidString: String(parts[1].prefix { $0 != "|" })) : nil, bonus = !["quest", "goal", "milestone"].contains(kind)
            let quest = kind == "quest" ? key.flatMap { q[$0] } : nil, goalID = kind == "goal" ? key : kind == "milestone" ? key.flatMap { m[$0] } : quest?.goalID, cat = (quest?.categoryID ?? goalID.flatMap { g[$0]?.categoryID }).flatMap { c[$0] }
            let name = bonus ? "Bonuses" : cat?.name ?? "No category"; out[name, default: .init(name: name, color: bonus ? "rank" : cat?.color ?? "gray", xp: 0)].xp += l.delta
        }
        return out.values.sorted { ($1.xp, $0.name) < ($0.xp, $1.name) }
    }
    /// The last seven days of each routine.
    public func routineWeek() throws -> (days: [Day], rows: [RoutineRow]) {
        let days = (-6...0).map(today.adding(days:)); var rows: [RoutineRow] = []
        for q in try items(from: days[0], through: today) where q.recurrence != nil {
            let i = rows.firstIndex { $0.id == q.questID } ?? { rows.append(.init(id: q.questID, title: q.title, marks: Array(repeating: .none, count: 7))); return rows.count - 1 }()
            rows[i].marks[days[0].days(until: q.day)] = switch q.status { case .completed: .done; case .skipped: .skipped; case .pending: q.day == today ? .open : .missed }
        }
        return (days, rows)
    }
}
