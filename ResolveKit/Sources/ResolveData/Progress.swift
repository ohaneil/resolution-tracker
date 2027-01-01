import Foundation

public enum GoalProgress: Equatable, Sendable {
    case metric(current: Double, start: Double, target: Double, unit: String)
    case milestones(done: Int, total: Int)
    /// Nothing measurable was set, so no percentage is shown.
    case none
    public var fraction: Double? {
        switch self {
        case .metric(let c, let s, let t, _): min(1, max(0, (c - s) / (t - s)))
        case .milestones(let d, let n): Double(d) / Double(n)
        case .none: nil
        }
    }
    public static func of(_ g: Goal, milestones: [Milestone]) -> GoalProgress {
        if let t = g.metricTarget, let s = g.metricStart, t != s { return .metric(current: g.metricCurrent ?? s, start: s, target: t, unit: g.unit) }
        return milestones.isEmpty ? .none : .milestones(done: milestones.filter { $0.completedAt != nil }.count, total: milestones.count)
    }
}
