import Foundation
import ResolveDomain

public enum ReminderPlan {
    public struct Entry: Hashable, Sendable { public var id: String, title, body: String, day: Day, minute: Int }

    /// Quiet hours may cross midnight. Equal start and end means none.
    public static func isQuiet(_ minute: Int, start: Int, end: Int) -> Bool {
        start == end ? false : start < end ? (start..<end).contains(minute) : minute >= start || minute < end
    }
    /// The next dated notifications, soonest first. iOS keeps at most 64 pending, so the list stays under that.
    public static func upcoming(_ reminders: [Reminder], today: Day, nowMinute: Int, quiet: (start: Int, end: Int), isRest: (Day) -> Bool, limit: Int = 60, horizon: Int = 60) -> [Entry] {
        let on = reminders.filter { $0.enabled && !isQuiet($0.minute, start: quiet.start, end: quiet.end) }.sorted { ($0.minute, $0.id.uuidString) < ($1.minute, $1.id.uuidString) }
        var out: [Entry] = []
        for i in 0..<horizon where out.count < limit {
            let d = today.adding(days: i); if isRest(d) { continue }
            for r in on where (i > 0 || r.minute > nowMinute) && (r.monthDay.map { d.dayOfMonth == min($0, d.daysInMonth) } ?? (r.weekdays.isEmpty || r.weekdays.contains(d.weekday))) {
                out.append(Entry(id: "\(r.id.uuidString)|\(d)", title: r.title, body: r.body, day: d, minute: r.minute))
            }
        }
        return Array(out.prefix(limit))
    }
}

extension ResolveStore {
    /// Adds the suggested reminders, all off. Fixed ids keep them from doubling when devices merge.
    public func addSuggestedReminders() throws {
        let list: [(String, String, String, Int, [Int], Int?)] = [
            ("0001", "Morning review", "Pick what matters today.", 7 * 60, [], nil), ("0002", "After school", "See what's planned for this afternoon.", 15 * 60 + 30, [2, 3, 4, 5, 6], nil),
            ("0003", "Evening review", "Check off what you finished.", 20 * 60 + 30, [], nil), ("0004", "Sunday review", "Look back and plan the week.", 17 * 60, [1], nil),
            ("0005", "Monthly check-in", "See how your milestones are going.", 17 * 60, [], 1)]
        let have = Set(try all(Reminder.self).map(\.id)), gone = Set(try all(Tombstone.self).map(\.id))
        try write { for (n, t, b, m, w, md) in list {
            let id = UUID(uuidString: "5E501E00-0000-4000-8000-00000000\(n)")!
            if !have.contains(id), !gone.contains(id.uuidString) { let r = Reminder(id: id, title: t, body: b, minute: m, weekdays: w, monthDay: md, now: .distantPast); context.insert(r) }
        } }
    }
    public func upcomingReminders() throws -> [ReminderPlan.Entry] {
        let p = try profile, d = today, minute = Int(now().timeIntervalSince(d.date(in: timeZone())) / 60)
        var rest: [Day: Bool] = [:]; for i in 0..<60 { let x = d.adding(days: i); rest[x] = try isRest(x) }
        return ReminderPlan.upcoming(try all(Reminder.self), today: d, nowMinute: minute, quiet: (p.quietStart, p.quietEnd), isRest: { rest[$0] ?? false })
    }
}
