import Foundation

/// A calendar date with no time or time zone. Scheduling uses `Day`; only events use `Date`.
public struct Day: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    /// Sortable `yyyymmdd` value, for example 20270309.
    public let value: Int

    public init?(value: Int) {
        let (y, m, d) = (value / 10_000, value / 100 % 100, value % 100)
        guard (1...9999).contains(y), (1...12).contains(m), d >= 1, d <= Day.length(ofMonth: m, year: y) else { return nil }
        self.value = value
    }

    public init?(year: Int, month: Int, day: Int) {
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        self.init(value: year * 10_000 + month * 100 + day)
    }

    /// The local calendar date of an instant in a time zone.
    public init(_ date: Date, in timeZone: TimeZone) {
        let c = Day.gregorian(timeZone).dateComponents([.year, .month, .day], from: date)
        value = c.year! * 10_000 + c.month! * 100 + c.day!
    }

    private init(utc date: Date) { self.init(date, in: Day.utc) }

    public var year: Int { value / 10_000 }
    public var month: Int { value / 100 % 100 }
    public var dayOfMonth: Int { value % 100 }
    public var description: String { String(format: "%04d-%02d-%02d", year, month, dayOfMonth) }

    public static func < (a: Day, b: Day) -> Bool { a.value < b.value }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let text = try c.decode(String.self)
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let day = Day(year: parts[0], month: parts[1], day: parts[2]) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not a calendar date: \(text)")
        }
        self = day
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }

    // MARK: Arithmetic. Done in UTC, so daylight saving can never add or drop a day.

    private static let utc = TimeZone(identifier: "UTC")!
    private static func gregorian(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c
    }
    private var utcDate: Date {
        Day.gregorian(Day.utc).date(from: DateComponents(year: year, month: month, day: dayOfMonth))!
    }

    public func adding(days: Int) -> Day { Day(utc: utcDate.addingTimeInterval(Double(days) * 86_400)) }
    public func days(until other: Day) -> Int { Int((other.utcDate.timeIntervalSince(utcDate) / 86_400).rounded()) }

    /// 1 is Sunday, 7 is Saturday, matching `Calendar`.
    public var weekday: Int { Day.gregorian(Day.utc).component(.weekday, from: utcDate) }
    /// Weeks run Monday to Sunday.
    public var startOfWeek: Day { adding(days: -((weekday + 5) % 7)) }
    public var week: [Day] { let s = startOfWeek; return (0..<7).map { s.adding(days: $0) } }
    /// Stable week identity: the Monday that starts it.
    public var weekKey: String { startOfWeek.description }
    public var daysInMonth: Int { Day.length(ofMonth: month, year: year) }

    /// An instant on this date. Times skipped by daylight saving move forward to the next valid time.
    public func date(minutes: Int = 0, in zone: TimeZone) -> Date {
        let c = Day.gregorian(zone)
        return c.date(from: DateComponents(year: year, month: month, day: dayOfMonth, hour: minutes / 60, minute: minutes % 60))!
    }

    private static func length(ofMonth m: Int, year y: Int) -> Int {
        switch m {
        case 2: (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }
}
