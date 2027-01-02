import Foundation

public enum Difficulty: String, CaseIterable, Codable, Sendable { case routine, standard, major }

public enum AwardKind: String, CaseIterable, Codable, Sendable {
    case routine, standard, major, dailyPriorities, weeklyTarget, weeklyReflection, milestone, goal
}

public struct RewardTable: Sendable {
    public let version: Int
    let amounts: [AwardKind: Int]
    public func xp(for kind: AwardKind) -> Int { amounts[kind]! }

    /// Starting values. Past XP keeps the amount it was awarded if these change.
    public static let v1 = RewardTable(version: 1, amounts: [
        .routine: 20, .standard: 30, .major: 50, .dailyPriorities: 50, .weeklyTarget: 150,
        .weeklyReflection: 50, .milestone: 500, .goal: 2_000,
    ])
}

extension Difficulty {
    public var awardKind: AwardKind {
        switch self { case .routine: .routine; case .standard: .standard; case .major: .major }
    }
}

/// What an award is for. The same real event always gives the same text.
public enum Subject {
    public static func quest(_ occurrenceID: String) -> String { "quest:\(occurrenceID)" }
    public static func daily(_ day: Day) -> String { "daily:\(day)" }
    public static func weeklyTarget(_ day: Day) -> String { "week-target:\(day.weekKey)" }
    public static func weeklyReflection(_ day: Day) -> String { "week-reflection:\(day.weekKey)" }
    public static func milestone(_ id: UUID) -> String { "milestone:\(id.uuidString)" }
    public static func goal(_ id: UUID) -> String { "goal:\(id.uuidString)" }
}

/// One immutable line in the XP ledger.
///
/// Each subject has a chain: award 0, reversal 0, award 1, reversal 1, and so on. Because a key is fixed by
/// its place in the chain, repeated taps, retries and merges between devices produce the same key, never a second award.
public struct LedgerLine: Hashable, Codable, Sendable {
    public var key: String
    public var subject: String
    public var kind: AwardKind
    public var cycle: Int
    public var isReversal: Bool
    /// XP as applied at the time. Negative for a reversal.
    public var delta: Int
    public var title: String
    /// The scheduled day the award belongs to, which can be earlier than `createdAt` for a backfill.
    public var day: Day
    public var createdAt: Date
    public var rewardVersion: Int

    public init(subject: String, kind: AwardKind, cycle: Int, isReversal: Bool, delta: Int, title: String, day: Day, createdAt: Date, rewardVersion: Int) {
        key = Self.key(subject: subject, cycle: cycle, isReversal: isReversal)
        self.subject = subject; self.kind = kind; self.cycle = cycle; self.isReversal = isReversal
        self.delta = delta; self.title = title; self.day = day; self.createdAt = createdAt; self.rewardVersion = rewardVersion
    }
    public static func key(subject: String, cycle: Int, isReversal: Bool) -> String { "\(subject)#\(isReversal ? "reverse" : "award")\(cycle)" }
    /// For a reversal, the award it cancels.
    public var reversedKey: String? { isReversal ? Self.key(subject: subject, cycle: cycle, isReversal: false) : nil }
}

public enum Ledger {
    /// Sum of awards that have not been reversed. Never negative, and independent of line order.
    public static func balance(_ lines: some Sequence<LedgerLine>) -> Int {
        var awards: [String: Int] = [:], reversed: Set<String> = []
        for l in lines { if let r = l.reversedKey { reversed.insert(r) } else { awards[l.key] = l.delta } }
        return awards.reduce(0) { reversed.contains($1.key) ? $0 : $0 + $1.value }
    }

    public static func isAwarded(_ chain: some Sequence<LedgerLine>) -> Bool {
        var awards: Set<Int> = [], reversals: Set<Int> = []
        for l in chain { if l.isReversal { reversals.insert(l.cycle) } else { awards.insert(l.cycle) } }
        return !awards.subtracting(reversals).isEmpty
    }

    /// The line that grants this award, or nil if it is already granted.
    /// Earning it again after an undo restores the original amount.
    public static func award(_ subject: String, kind: AwardKind, title: String, day: Day, chain: [LedgerLine], table: RewardTable, now: Date) -> LedgerLine? {
        guard !isAwarded(chain) else { return nil }
        let past = chain.filter { !$0.isReversal }.sorted { $0.cycle < $1.cycle }
        return LedgerLine(subject: subject, kind: past.first?.kind ?? kind, cycle: (past.last?.cycle ?? -1) + 1, isReversal: false,
                          delta: past.first?.delta ?? table.xp(for: kind), title: title, day: day, createdAt: now,
                          rewardVersion: past.first?.rewardVersion ?? table.version)
    }

    /// The line that cancels the current award, or nil if there is nothing to cancel.
    public static func reversal(chain: [LedgerLine], now: Date) -> LedgerLine? {
        let reversed = Set(chain.filter(\.isReversal).map(\.cycle))
        guard let a = chain.first(where: { !$0.isReversal && !reversed.contains($0.cycle) }) else { return nil }
        return LedgerLine(subject: a.subject, kind: a.kind, cycle: a.cycle, isReversal: true, delta: -a.delta, title: a.title,
                          day: a.day, createdAt: now, rewardVersion: a.rewardVersion)
    }

    /// Combines two ledgers. Same key means same event; if the copies differ, both devices pick the same one.
    public static func merge(_ a: [LedgerLine], _ b: [LedgerLine]) -> [LedgerLine] {
        Dictionary((a + b).map { ($0.key, $0) }) { x, y in
            (x.createdAt, x.delta, x.title) <= (y.createdAt, y.delta, y.title) ? x : y
        }.values.sorted { ($0.createdAt, $0.key) < ($1.createdAt, $1.key) }
    }
}
