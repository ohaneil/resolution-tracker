import Foundation

public enum Tier: Int, CaseIterable, Sendable, Codable {
    case bronze, silver, gold, platinum, diamond, elite, champion, legend

    public var name: String {
        switch self {
        case .bronze: "Bronze"; case .silver: "Silver"; case .gold: "Gold"; case .platinum: "Platinum"
        case .diamond: "Diamond"; case .elite: "Elite"; case .champion: "Champion"; case .legend: "Legend"
        }
    }
}

/// One step on the ladder: a tier and a division (1...3), or Legend with no division.
public struct Rank: Hashable, Sendable, Comparable {
    public let tier: Tier
    public let division: Int?

    /// Position on the ladder: Bronze I is 0, Legend is 21.
    public var index: Int { tier.rawValue * 3 + (division ?? 1) - 1 }
    public init?(index: Int) {
        guard (0...21).contains(index), let tier = Tier(rawValue: index / 3) else { return nil }
        self.tier = tier
        division = tier == .legend ? nil : index % 3 + 1
    }
    public var name: String { division.map { tier.name + " " + String(repeating: "I", count: $0) } ?? tier.name }
    public static func < (a: Rank, b: Rank) -> Bool { a.index < b.index }
}

public struct RankLadder: Sendable {
    /// Lifetime XP at which each tier starts.
    public let tierStarts: [Int]
    /// Threshold for every rank index, 0...21.
    public let thresholds: [Int]

    public init(tierStarts: [Int]) {
        precondition(tierStarts.count == Tier.allCases.count && tierStarts.first == 0 && zip(tierStarts, tierStarts.dropFirst()).allSatisfy(<),
                     "Tier starts must begin at 0 and increase")
        self.tierStarts = tierStarts
        var t: [Int] = []
        for (l, n) in zip(tierStarts, tierStarts.dropFirst()) {
            let span = n - l
            t += [l, l + (span + 2) / 3, l + (2 * span + 2) / 3]   // integer ceilings
        }
        thresholds = t + [tierStarts.last!]
    }

    /// Starting values. Past XP keeps the amount it was awarded if these change.
    public static let standard = RankLadder(tierStarts: [0, 1_500, 4_500, 9_000, 16_000, 26_000, 40_000, 60_000])

    public func standing(xp raw: Int) -> Standing {
        let xp = max(0, raw)
        let i = thresholds.lastIndex { $0 <= xp }!
        let rank = Rank(index: i)!
        guard i + 1 < thresholds.count else { return Standing(xp: xp, rank: rank, next: nil, nextThreshold: nil, progress: 1) }
        let lo = thresholds[i], hi = thresholds[i + 1]
        return Standing(xp: xp, rank: rank, next: Rank(index: i + 1), nextThreshold: hi,
                        progress: min(1, max(0, Double(xp - lo) / Double(hi - lo))))
    }
}

public struct Standing: Equatable, Sendable {
    public let xp: Int
    public let rank: Rank
    /// Nil at Legend.
    public let next: Rank?
    public let nextThreshold: Int?
    public let progress: Double
    public var xpToNext: Int? { nextThreshold.map { $0 - xp } }
}
