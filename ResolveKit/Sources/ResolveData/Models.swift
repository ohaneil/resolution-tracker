import Foundation
import ResolveDomain
import SwiftData

// Rows link by id, not by relationship, so merging two devices' data never depends on insertion order.
// Every editable row carries `updatedAt`; deletions leave a `Tombstone`.

public enum SchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [Profile.self, GoalCategory.self, Goal.self, Milestone.self, Quest.self, Occurrence.self, LedgerRow.self, RankRecord.self,
         RestDay.self, WeeklyTarget.self, Reflection.self, Reminder.self, Tombstone.self]
    }
}

/// Adds the history of each goal's number. Every table from version 1 is unchanged.
public enum SchemaV2: VersionedSchema {
    public static let versionIdentifier = Schema.Version(2, 0, 0)
    public static var models: [any PersistentModel.Type] { SchemaV1.models + [MetricPoint.self] }
}

public enum ResolveMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    public static var stages: [MigrationStage] { [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)] }
}

/// A goal's number on one day.
@Model public final class MetricPoint {
    @Attribute(.unique) public var id: String
    public var goalID: UUID
    public var dayValue: Int
    public var value: Double
    public var updatedAt: Date
    public init(goalID: UUID, day: Day, value: Double, now: Date) { id = "\(goalID.uuidString)|\(day)"; self.goalID = goalID; dayValue = day.value; self.value = value; updatedAt = now }
}

public enum ItemStatus: String, Codable, Sendable, CaseIterable { case active, completed, archived }
public enum OccurrenceStatus: String, Codable, Sendable { case pending, completed, skipped }

@Model public final class Profile {
    @Attribute(.unique) public var id: String
    public var ownerID: UUID
    /// Weekdays that are rest days by default, 1 Sunday through 7 Saturday.
    public var restWeekdays: [Int]
    public var quietStart: Int
    public var quietEnd: Int
    public var onboarded: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public static let singletonID = "profile"
    public init(now: Date) {
        id = Self.singletonID; ownerID = UUID(); restWeekdays = []; quietStart = 22 * 60; quietEnd = 7 * 60
        onboarded = false; createdAt = now; updatedAt = now
    }
}

@Model public final class GoalCategory {
    @Attribute(.unique) public var id: UUID
    public var name: String
    /// Design token: blue, orange, green, plum, teal, gray.
    public var color: String
    public var order: Int
    public var archivedAt: Date?
    public var updatedAt: Date
    public init(id: UUID = UUID(), name: String, color: String, order: Int, now: Date) {
        self.id = id; self.name = name; self.color = color; self.order = order; updatedAt = now
    }
}

@Model public final class Goal {
    @Attribute(.unique) public var id: UUID
    public var categoryID: UUID?
    public var title: String
    public var notes: String
    public var unit: String
    public var metricStart: Double?
    public var metricCurrent: Double?
    public var metricTarget: Double?
    public var startDay: Int
    public var targetDay: Int?
    /// A major yearly goal earns XP when achieved.
    public var isMajor: Bool
    public var statusRaw: String
    public var completedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public init(id: UUID = UUID(), title: String, startDay: Day, now: Date) {
        self.id = id; self.title = title; notes = ""; unit = ""; self.startDay = startDay.value
        isMajor = true; statusRaw = ItemStatus.active.rawValue; createdAt = now; updatedAt = now
    }
    public var status: ItemStatus { ItemStatus(rawValue: statusRaw) ?? .active }
}

@Model public final class Milestone {
    @Attribute(.unique) public var id: UUID
    public var goalID: UUID
    public var title: String
    /// What has to be true for this to count as done.
    public var criteria: String
    public var targetDay: Int?
    public var earnsXP: Bool
    public var order: Int
    public var completedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public init(id: UUID = UUID(), goalID: UUID, title: String, order: Int, now: Date) {
        self.id = id; self.goalID = goalID; self.title = title; criteria = ""; earnsXP = true; self.order = order; createdAt = now; updatedAt = now
    }
}

/// A quest template. The things you check off are its `Occurrence`s.
@Model public final class Quest {
    @Attribute(.unique) public var id: UUID
    public var goalID: UUID?
    public var milestoneID: UUID?
    public var categoryID: UUID?
    public var title: String
    public var notes: String
    public var difficultyRaw: String
    public var recurrenceCode: String?
    public var startDay: Int
    public var endDay: Int?
    /// Minutes after midnight, local time. Nil means any time.
    public var startMinute: Int?
    public var durationMinutes: Int?
    public var isPriority: Bool
    public var archivedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public init(id: UUID = UUID(), title: String, startDay: Day, now: Date) {
        self.id = id; self.title = title; notes = ""; difficultyRaw = Difficulty.standard.rawValue; self.startDay = startDay.value
        isPriority = false; createdAt = now; updatedAt = now
    }
    public var difficulty: Difficulty { Difficulty(rawValue: difficultyRaw) ?? .standard }
    public var recurrence: Recurrence? { recurrenceCode.flatMap(Recurrence.init(code:)) }
}

@Model public final class Occurrence {
    /// Template id plus original date, so every device generates the same one.
    @Attribute(.unique) public var id: String
    public var questID: UUID
    public var originalDay: Int
    public var scheduledDay: Int
    public var statusRaw: String
    public var isPriority: Bool
    public var completedAt: Date?
    public var updatedAt: Date
    public init(questID: UUID, day: Day, isPriority: Bool, now: Date) {
        id = OccurrenceID.make(template: questID, originalDay: day); self.questID = questID; originalDay = day.value; scheduledDay = day.value
        statusRaw = OccurrenceStatus.pending.rawValue; self.isPriority = isPriority; updatedAt = now
    }
    public var status: OccurrenceStatus { OccurrenceStatus(rawValue: statusRaw) ?? .pending }
    public var day: Day { Day(value: scheduledDay)! }
    public var wasMoved: Bool { scheduledDay != originalDay }
}

/// Append-only. Rows are inserted, never edited.
@Model public final class LedgerRow {
    @Attribute(.unique) public var key: String
    public var subject: String
    public var kindRaw: String
    public var cycle: Int
    public var isReversal: Bool
    public var delta: Int
    public var title: String
    public var dayValue: Int
    public var createdAt: Date
    public var rewardVersion: Int
    public init(_ l: LedgerLine) {
        key = l.key; subject = l.subject; kindRaw = l.kind.rawValue; cycle = l.cycle; isReversal = l.isReversal; delta = l.delta
        title = l.title; dayValue = l.day.value; createdAt = l.createdAt; rewardVersion = l.rewardVersion
    }
    public var line: LedgerLine {
        LedgerLine(subject: subject, kind: AwardKind(rawValue: kindRaw)!, cycle: cycle, isReversal: isReversal, delta: delta, title: title,
                   day: Day(value: dayValue)!, createdAt: createdAt, rewardVersion: rewardVersion)
    }
}

/// The first time a rank was reached. `corrected` marks one that an undo later took back.
@Model public final class RankRecord {
    @Attribute(.unique) public var index: Int
    public var reachedAt: Date
    public var triggerKey: String
    public var corrected: Bool
    public init(index: Int, reachedAt: Date, triggerKey: String) { self.index = index; self.reachedAt = reachedAt; self.triggerKey = triggerKey; corrected = false }
}

@Model public final class RestDay {
    @Attribute(.unique) public var dayValue: Int
    /// False records that a usual rest day was turned off for this date.
    public var isRest: Bool
    public var updatedAt: Date
    public init(day: Day, isRest: Bool, now: Date) { dayValue = day.value; self.isRest = isRest; updatedAt = now }
}

@Model public final class WeeklyTarget {
    /// The Monday that starts the week.
    @Attribute(.unique) public var weekDay: Int
    public var quests: Int
    public var updatedAt: Date
    public init(week: Day, quests: Int, now: Date) { weekDay = week.startOfWeek.value; self.quests = quests; updatedAt = now }
}

@Model public final class Reflection {
    /// `daily:2027-03-09` or `weekly:2027-03-08`.
    @Attribute(.unique) public var id: String
    public var isWeekly: Bool
    public var dayValue: Int
    public var wentWell: String
    public var obstacles: String
    public var next: String
    public var updatedAt: Date
    public init(day: Day, isWeekly: Bool, now: Date) {
        let d = isWeekly ? day.startOfWeek : day
        id = Self.key(day: day, isWeekly: isWeekly); self.isWeekly = isWeekly; dayValue = d.value; wentWell = ""; obstacles = ""; next = ""; updatedAt = now
    }
    public static func key(day: Day, isWeekly: Bool) -> String { isWeekly ? "weekly:\(day.startOfWeek)" : "daily:\(day)" }
    public var isEmpty: Bool { [wentWell, obstacles, next].allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
}

@Model public final class Reminder {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var body: String
    public var minute: Int
    /// Empty means every day.
    public var weekdays: [Int]
    /// Set for a monthly reminder.
    public var monthDay: Int?
    public var enabled: Bool
    public var updatedAt: Date
    public init(id: UUID = UUID(), title: String, body: String, minute: Int, weekdays: [Int] = [], monthDay: Int? = nil, now: Date) {
        self.id = id; self.title = title; self.body = body; self.minute = minute; self.weekdays = weekdays; self.monthDay = monthDay; enabled = false; updatedAt = now
    }
}

@Model public final class Tombstone {
    @Attribute(.unique) public var id: String
    public var deletedAt: Date
    public init(id: String, deletedAt: Date) { self.id = id; self.deletedAt = deletedAt }
}
