import ResolveData
import ResolveDomain
import SwiftUI

// Posters: each part of life is a color with its own drawn artwork. Gold is rank progress, red is now.

nonisolated enum Palette {
    static let rank = adaptive(0xB98A1D, 0xDFB345)
    static let now = adaptive(0xD11F3A, 0xFF6478)
    static let fill = adaptive(0xF3F3F4, 0x1A1A1C)
    static let track = adaptive(0xE3E3E6, 0x2C2C30)
    static let secondary = adaptive(0x66666D, 0xA3A3AB)
    static let paper = adaptive(0xFFFFFF, 0x000000)
    static let names = ["blue", "orange", "green", "plum", "teal", "gray"]

    /// Solid blocks with white text. The same in light and dark.
    static func block(_ name: String) -> Color {
        switch name { case "blue": hex(0x2B5FD9); case "orange": hex(0xC2410C); case "green": hex(0x2B7A3D); case "plum": hex(0xA3327A); case "teal": hex(0x1F7378); default: hex(0x55555F) }
    }
    /// Outlines and marks on the page background.
    static func mark(_ name: String) -> Color {
        switch name {
        case "blue": adaptive(0x2B5FD9, 0x86A8FF); case "orange": adaptive(0xC2410C, 0xFF9058); case "green": adaptive(0x2B7A3D, 0x62C47D)
        case "plum": adaptive(0xA3327A, 0xE583C6); case "teal": adaptive(0x1F7378, 0x62C3C8); default: adaptive(0x55555F, 0xA3A3AB)
        }
    }
    static func hex(_ v: Int) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    /// The system asks for the right shade on whatever thread is drawing, so nothing here may belong to the main actor.
    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        #if os(macOS)
        func shade(_ v: Int) -> NSColor { NSColor(srgbRed: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1) }
        return Color(nsColor: NSColor(name: nil) { shade($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) })
        #else
        func shade(_ v: Int) -> UIColor { UIColor(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1) }
        return Color(uiColor: UIColor { shade($0.userInterfaceStyle == .dark ? dark : light) })
        #endif
    }
}

struct ProgressLine: View {
    var value: Double, color: Color = .primary, height: CGFloat = 4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { g in
            Capsule().fill(Palette.track).overlay(alignment: .leading) { Capsule().fill(color).frame(width: max(value > 0 ? height : 0, g.size.width * value)) }
        }
        .frame(height: height).animation(reduceMotion ? nil : .smooth(duration: 0.4), value: value).accessibilityHidden(true)
    }
}

/// The circle that completes or undoes a quest. Shape, not just color, shows the state.
struct CheckButton: View {
    let quest: QuestItem
    var tint: Color = .primary
    /// Set on a poster: white, with the check in the card's color.
    var poster: String?
    @Environment(AppModel.self) private var app
    @Environment(ResolveStore.self) private var store
    var body: some View {
        let future = quest.day > store.today && quest.status == .pending
        Button { app.toggle(quest) } label: {
            ZStack {
                switch quest.status {
                case .completed: Circle().fill(poster == nil ? tint : .white); Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(poster.map(Palette.block) ?? Palette.paper)
                case .skipped: Circle().strokeBorder(poster == nil ? Palette.secondary : .white, lineWidth: 2); Image(systemName: "minus").font(.system(size: 13, weight: .bold)).foregroundStyle(poster == nil ? Palette.secondary : .white)
                case .pending: Circle().strokeBorder(poster != nil ? .white : tint == .primary ? Palette.secondary : tint, style: StrokeStyle(lineWidth: poster == nil ? 2 : 3, dash: future ? [3, 3] : []))
                }
            }
            .frame(width: 28, height: 28).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(PressStyle()).disabled(future)
        .accessibilityLabel(quest.status == .pending ? "Complete \(quest.title)" : "Undo \(quest.title)")
        .accessibilityValue(future ? "Planned for later" : quest.status == .completed ? "Done" : quest.status == .skipped ? "Skipped" : "To do")
        .accessibilityIdentifier("check-\(quest.title)")
        #if os(iOS)
        .sensoryFeedback(.success, trigger: quest.status) { _, new in app.haptics && new == .completed }
        #endif
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1).opacity(configuration.isPressed ? 0.7 : 1) }
}

struct RankLine: View {
    @Environment(ResolveStore.self) private var store
    var body: some View {
        let s = store.standing
        HStack(spacing: 12) {
            RankEmblem(rank: s.rank).frame(width: 44, height: 44)
            VStack(spacing: 7) {
                ViewThatFits(in: .horizontal) {
                    HStack { Text(s.rank.name).fontWeight(.semibold); Spacer(); Text(s.caption).foregroundStyle(Palette.secondary) }
                    VStack(alignment: .leading) { Text(s.rank.name).fontWeight(.semibold); Text(s.caption).foregroundStyle(Palette.secondary) }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.subheadline).monospacedDigit()
                ProgressLine(value: s.progress, color: Palette.rank)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Rank \(s.rank.name), \(s.caption)")
    }
}
extension Standing { var caption: String { if let n = xpToNext, let r = next { "\(n.formatted()) XP to \(r.name)" } else { "\(xp.formatted()) lifetime XP" } } }

extension Day {
    /// Midday, so formatting lands on the right date in any time zone.
    var noon: Date { date(minutes: 720, in: .autoupdatingCurrent) }
    func text(_ f: Date.FormatStyle) -> String { noon.formatted(f) }
    var weekdayName: String { text(.dateTime.weekday(.wide)) }
    var monthDay: String { text(.dateTime.month(.wide).day()) }
    var short: String { text(.dateTime.month(.abbreviated).day()) }
    var weekTitle: String { let e = startOfWeek.adding(days: 6), s = startOfWeek; return s.month == e.month ? "\(s.monthDay) to \(e.dayOfMonth)" : "\(s.short) to \(e.short)" }
}
func clock(_ minute: Int) -> String { Day(year: 2027, month: 1, day: 4)!.date(minutes: minute, in: .autoupdatingCurrent).formatted(date: .omitted, time: .shortened) }
extension Recurrence {
    var text: String {
        let names = Calendar.current.shortWeekdaySymbols
        return switch self {
        case .daily: "Every day"
        case .weekly(let d): d.count == 7 ? "Every day" : d.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { names[$0 - 1] }.joined(separator: ", ")
        case .monthly(let d): "Monthly on day \(d)"
        }
    }
}
extension Difficulty { var label: String { rawValue.capitalized } }
extension QuestItem { var detail: String { [category, minute.map(clock)].compactMap(\.self).joined(separator: ", ") } }
/// Dates and minutes bridged to the system pickers.
extension Binding where Value == Day { var date: Binding<Date> { .init { wrappedValue.noon } set: { wrappedValue = Day($0, in: .autoupdatingCurrent) } } }
extension Binding where Value == Int {
    var time: Binding<Date> {
        .init { Day(Date.now, in: .autoupdatingCurrent).date(minutes: wrappedValue, in: .autoupdatingCurrent) } set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); wrappedValue = c.hour! * 60 + c.minute! }
    }
}
extension View {
    /// Plain rows on the page background, with swipe actions still available.
    func plainRow() -> some View { listRowSeparator(.hidden).listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)) }
}
