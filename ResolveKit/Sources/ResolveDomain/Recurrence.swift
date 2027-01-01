import Foundation

public enum Recurrence: Hashable, Sendable {
    case daily
    /// Weekday numbers, 1 Sunday through 7 Saturday.
    case weekly(Set<Int>)
    /// Day of the month. Shorter months use their last day.
    case monthly(Int)

    public func occurs(on day: Day) -> Bool {
        switch self {
        case .daily: true
        case .weekly(let days): days.contains(day.weekday)
        case .monthly(let d): day.dayOfMonth == min(d, day.daysInMonth)
        }
    }

    public func days(from start: Day, through end: Day) -> [Day] {
        guard start <= end else { return [] }
        return (0...start.days(until: end)).map(start.adding(days:)).filter(occurs(on:))
    }

    /// Storage form: `daily`, `weekly:2,4`, `monthly:31`.
    public var code: String {
        switch self {
        case .daily: "daily"
        case .weekly(let d): "weekly:" + d.sorted().map(String.init).joined(separator: ",")
        case .monthly(let d): "monthly:\(d)"
        }
    }

    public init?(code: String) {
        let parts = code.split(separator: ":", maxSplits: 1).map(String.init)
        switch (parts.first, parts.count) {
        case ("daily", 1): self = .daily
        case ("weekly", 2):
            let raw = parts[1].split(separator: ","), days = raw.compactMap { Int($0) }
            guard !days.isEmpty, days.count == raw.count, days.allSatisfy((1...7).contains) else { return nil }
            self = .weekly(Set(days))
        case ("monthly", 2):
            guard let d = Int(parts[1]), (1...31).contains(d) else { return nil }
            self = .monthly(d)
        default: return nil
        }
    }
}

public enum OccurrenceID {
    /// The same template and original date give the same id on every device, online or not.
    public static func make(template: UUID, originalDay: Day) -> String { "\(template.uuidString)|\(originalDay)" }
}
