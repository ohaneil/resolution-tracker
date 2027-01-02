import ResolveData
import ResolveDomain
import SwiftUI

/// Drawn artwork for each category color, pinned to the top right. The same shapes as web/art.js.
struct Artwork: View {
    let color: String
    var size = CGSize(width: 350, height: 250)
    /// Fades toward the words: sideways on wide cards, downward on tall ones.
    var fade = Fade.side
    enum Fade { case side, far, down }
    var body: some View {
        Canvas { c, _ in
            let w = size.width, h = size.height
            func stroke(_ p: Path, _ o: Double, _ width: CGFloat) { c.stroke(p, with: .color(.white.opacity(o)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)) }
            func line(_ pts: [CGPoint], closed: Bool = false) -> Path { var p = Path(); p.addLines(pts); if closed { p.closeSubpath() }; return p }
            switch color {
            case "orange":   // gears
                for (k, g) in [(w - 56, h * 0.3, 74.0, 14), (w * 0.5, h * 0.02, 42.0, 9), (w + 6, h * 0.98, 50.0, 10)].enumerated() {
                    let (x, y, r, n) = g, teeth = (0..<n * 4).map { i in let a = (Double(i) + (k == 0 ? 0 : 0.5)) * 2 * .pi / Double(n * 4), q = i % 4 < 2 ? r : r * 0.82; return CGPoint(x: x + q * cos(a), y: y + q * sin(a)) }
                    func disc(_ q: Double) -> Path { Path(ellipseIn: CGRect(x: x - q, y: y - q, width: q * 2, height: q * 2)) }
                    c.fill(line(teeth, closed: true), with: .color(.white.opacity(0.14))); c.fill(disc(r * 0.5), with: .color(.black.opacity(0.14))); c.fill(disc(r * 0.2), with: .color(.white.opacity(0.22)))
                }
            case "green":    // map contours
                for i in 0..<9 { let r = 20 + Double(i) * 21; stroke(line((0..<40).map { k in let a = Double(k) * .pi / 20, q = r * (1 + 0.13 * sin(a * 3 + Double(i) * 0.24) + 0.09 * cos(a * 2 - Double(i) * 0.1)); return CGPoint(x: w - 62 + q * 1.15 * cos(a), y: h * 0.36 + q * 0.8 * sin(a)) }, closed: true), 0.3, i % 4 == 0 ? 3 : 1.6) }
            case "blue":     // graph paper
                for x in stride(from: 6, to: w, by: 22) { stroke(line([CGPoint(x: x, y: 0), CGPoint(x: x, y: h)]), 0.11, 1) }
                for y in stride(from: 6, to: h, by: 22) { stroke(line([CGPoint(x: 0, y: y), CGPoint(x: w, y: y)]), 0.11, 1) }
                stroke(line((0..<60).map { i in let x = Double(i) / 59; return CGPoint(x: w * (0.4 + x * 0.62), y: h * (0.42 - 0.3 * sin(x * 7.5) * (0.35 + x))) }), 0.5, 4)
            case "plum":     // blocks
                for i in 0..<45 { let a = i % 5, b = i / 5; if (a * 7 + b * 3) % 5 < 3, a + b > 2 { c.fill(Path(roundedRect: CGRect(x: w - 26 - Double(4 - a) * 30, y: h * 0.04 + Double(b) * 30, width: 26, height: 26), cornerRadius: 5), with: .color(.white.opacity(0.1 + Double(a * b % 3) * 0.07))) } }
            case "teal":     // water
                for i in 0..<9 { stroke(line((0..<60).map { k in let x = Double(k) * 5; return CGPoint(x: w * 0.25 + x, y: h * 0.1 + Double(i) * 20 - 8 * sin(x / 32 * .pi)) }), 0.28 - Double(i) * 0.015, 3) }
            default:         // moon
                let x = w - 58, y = h * 0.34; var moon = Path(); moon.addEllipse(in: CGRect(x: x - 40, y: y - 40, width: 80, height: 80)); var bite = Path(); bite.addEllipse(in: CGRect(x: x - 9, y: y - 42, width: 68, height: 68))
                c.fill(moon.subtracting(bite), with: .color(.white.opacity(0.26)))
                for i in 0..<3 { let r = 66 + Double(i) * 20; var p = Path(); p.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false); stroke(p, 0.2 - Double(i) * 0.04, 2) }
            }
        }
        .frame(width: size.width, height: size.height)
        .mask {
            switch fade {
            case .side: LinearGradient(stops: [.init(color: .clear, location: 0.24), .init(color: .black, location: 0.66)], startPoint: .leading, endPoint: .trailing)
            case .far: LinearGradient(stops: [.init(color: .clear, location: 0.46), .init(color: .black, location: 0.92)], startPoint: .leading, endPoint: .trailing)
            case .down: LinearGradient(stops: [.init(color: .black, location: 0.24), .init(color: .clear, location: 0.56)], startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// A solid color card with its category's artwork behind white text.
    func poster(_ color: String, radius: CGFloat = 24, art: CGSize = CGSize(width: 350, height: 250), fade: Artwork.Fade = .side, shift: CGSize = .zero) -> some View {
        foregroundStyle(.white).background(alignment: .topTrailing) { Artwork(color: color, size: art, fade: fade).offset(shift) }.background(Palette.block(color)).clipShape(.rect(cornerRadius: radius))
    }
    /// A quiet panel for charts and lists.
    func panel() -> some View { padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Palette.fill, in: .rect(cornerRadius: 20)) }
}
extension Font {
    /// Rounded numerals for figures.
    static func figure(_ style: TextStyle, _ weight: Weight = .bold) -> Font { .system(style, design: .rounded, weight: weight).monospacedDigit() }
}

struct Meter: View {
    let value: Double
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        GeometryReader { g in Capsule().fill(.black.opacity(0.26)).overlay(alignment: .leading) { Capsule().fill(.white).frame(width: value > 0 ? max(7, g.size.width * value) : 0) } }.frame(height: 7).animation(still ? nil : .smooth(duration: 0.4), value: value).accessibilityHidden(true)
    }
}

/// The crest inside a ring that fills toward the next division.
struct RankBadge: View {
    var size: CGFloat = 76
    @Environment(ResolveStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let s = store.standing
        ZStack { Circle().stroke(Palette.track, lineWidth: size * 0.08); Circle().trim(from: 0, to: s.progress).stroke(Palette.rank, style: StrokeStyle(lineWidth: size * 0.08, lineCap: .round)).rotationEffect(.degrees(-90)).animation(still ? nil : .smooth(duration: 0.5), value: s.progress); RankEmblem(rank: s.rank).padding(size * 0.15) }
            .padding(size * 0.04).frame(width: size, height: size).accessibilityElement(children: .ignore).accessibilityLabel("Rank \(s.rank.name), \(s.caption)")
    }
}

// MARK: Charts

struct NumberChart: View {
    let points: [MetricValue], target: Double, end: Day?, color: Color
    var body: some View {
        Canvas { c, size in
            guard let first = points.first, let last = points.last else { return }
            let to = max(end ?? last.day, last.day), span = Double(max(1, first.day.days(until: to))), all = points.map(\.value) + [target], lo = all.min()!, hi = all.max()!, pad = (hi == lo ? 1 : hi - lo) * 0.12
            func at(_ d: Day, _ v: Double) -> CGPoint { CGPoint(x: 8 + Double(first.day.days(until: d)) / span * (size.width - 16), y: size.height - 8 - (v - lo + pad) / (hi - lo + pad * 2) * (size.height - 16)) }
            func style(_ w: CGFloat, _ dash: [CGFloat] = []) -> StrokeStyle { StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round, dash: dash) }
            var goal = Path(); goal.move(to: CGPoint(x: 4, y: at(to, target).y)); goal.addLine(to: CGPoint(x: size.width - 4, y: at(to, target).y)); c.stroke(goal, with: .color(color), style: style(1.5, [2, 5]))
            if points.count > 1 {
                var p = Path(); p.addLines(points.map { at($0.day, $0.value) }); var area = p; area.addLine(to: CGPoint(x: at(last.day, 0).x, y: size.height)); area.addLine(to: CGPoint(x: at(first.day, 0).x, y: size.height)); area.closeSubpath()
                c.fill(area, with: .color(color.opacity(0.14))); c.stroke(p, with: .color(color), style: style(3))
            }
            if to > last.day { var p = Path(); p.move(to: at(last.day, last.value)); p.addLine(to: at(to, target)); c.stroke(p, with: .color(color.opacity(0.6)), style: style(2, [1, 6])) }
            let m = at(last.day, last.value), dot = Path(ellipseIn: CGRect(x: m.x - 6, y: m.y - 6, width: 12, height: 12)); c.fill(dot, with: .color(Palette.fill)); c.stroke(dot, with: .color(color), lineWidth: 3)
        }
        .frame(height: 140).accessibilityHidden(true)
    }
}
struct DotGrid: View {
    let done: Int, total: Int, color: Color
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 22, maximum: 30), spacing: 7)], alignment: .leading, spacing: 7) { ForEach(0..<total, id: \.self) { i in Circle().fill(i < done ? color : .clear).strokeBorder(i < done ? color : color.opacity(0.4), lineWidth: 2).aspectRatio(1, contentMode: .fit) } }.accessibilityHidden(true)
    }
}
struct WeekBars: View {
    let values: [Int], color: Color
    var last: Color?
    var body: some View {
        let top = CGFloat(max(1, values.max() ?? 1))
        HStack(alignment: .bottom, spacing: 7) { ForEach(Array(values.enumerated()), id: \.offset) { i, v in UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 5).fill(i == values.count - 1 ? last ?? color : color).frame(height: max(4, CGFloat(v) / top * 86)) } }.frame(height: 86, alignment: .bottom).accessibilityHidden(true)
    }
}
/// All 22 steps from Bronze I to Legend.
struct RankLadderStrip: View {
    let index: Int
    var body: some View { HStack(spacing: 3) { ForEach(0..<22, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(i == 21 ? TierColor.of(.legend).light : TierColor.of(Rank(index: i)!.tier).deep).opacity(i <= index ? 1 : 0.28).frame(height: i == index ? 22 : 10) } }.frame(height: 22).accessibilityHidden(true) }
}

struct TierColor {
    let light: Color, main: Color, deep: Color, ink: Color
    private static let all: [[Int]] = [[0xF0B384, 0xD58A4B, 0xB06A2F, 0x2B1204], [0xEAF0F6, 0xC3D0DC, 0x98A9B9, 0x141D26], [0xFFDD6B, 0xFFC52E, 0xDD9200, 0x2B1A00], [0xB5F0EA, 0x79DDD4, 0x43B5AF, 0x04272A], [0xB9DFFF, 0x79C2FB, 0x4A9FF0, 0x041A40], [0xFFC0CB, 0xFF8A9F, 0xEE6079, 0x35020F], [0xFFC98A, 0xFF9F42, 0xF0731C, 0x3A0D00], [0x4B4B57, 0x2A2A32, 0x121216, 0xFFCF4A]]
    static func of(_ t: Tier) -> TierColor { let c = all[t.rawValue].map(Palette.hex); return TierColor(light: c[0], main: c[1], deep: c[2], ink: c[3]) }
}
/// The tier's metal, folded into large flat planes.
struct TierFacets: View {
    let tier: Tier
    var body: some View {
        Canvas { c, size in
            let t = TierColor.of(tier), s = max(size.width / 390, size.height / 470), dx = (size.width - 390 * s) / 2
            func plane(_ p: [(CGFloat, CGFloat)], _ color: Color) { var q = Path(); q.addLines(p.map { CGPoint(x: dx + $0.0 * s, y: $0.1 * s) }); q.closeSubpath(); c.fill(q, with: .color(color)); c.stroke(q, with: .color(color), lineWidth: 1) }
            plane([(0, 0), (195, 0), (120, 210)], t.light.mix(with: t.main, by: 0.5)); plane([(195, 0), (390, 0), (300, 190)], t.main.mix(with: t.deep, by: 0.2)); plane([(195, 0), (300, 190), (195, 300), (120, 210)], t.main); plane([(0, 0), (120, 210), (0, 330)], t.main.mix(with: t.deep, by: 0.3))
            plane([(390, 0), (390, 300), (300, 190)], t.main.mix(with: t.deep, by: 0.8)); plane([(120, 210), (195, 300), (90, 470), (0, 470), (0, 330)], t.main.mix(with: t.deep, by: 0.55)); plane([(300, 190), (390, 300), (390, 470), (270, 470), (195, 300)], t.deep); plane([(195, 300), (270, 470), (90, 470)], t.main.mix(with: t.deep, by: 0.8))
        }.accessibilityHidden(true)
    }
}
struct RoutineGrid: View {
    @Environment(ResolveStore.self) private var store
    var body: some View {
        if let w = try? store.routineWeek(), !w.rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Routines, last 7 days").font(.title3.bold())
                Grid(horizontalSpacing: 5, verticalSpacing: 7) {
                    GridRow { Color.clear.frame(width: 0, height: 0); ForEach(w.days, id: \.self) { d in Text(d.text(.dateTime.weekday(.narrow))).font(.caption).fontWeight(d == store.today ? .heavy : .regular).foregroundStyle(d == store.today ? .primary : Palette.secondary) } }.accessibilityHidden(true)
                    ForEach(w.rows) { r in GridRow { Text(r.title).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading); ForEach(Array(r.marks.enumerated()), id: \.offset) { _, m in mark(m) } }.accessibilityElement(children: .ignore).accessibilityLabel("\(r.title), done \(r.marks.filter { $0 == .done }.count) of \(r.marks.filter { [.done, .missed].contains($0) }.count) planned days") }
                }
            }
        }
    }
    private func mark(_ m: RoutineMark) -> some View {
        let s = RoundedRectangle(cornerRadius: 7)
        return Group { switch m { case .done: s.fill(.primary); case .missed: s.fill(Palette.track); case .skipped: s.strokeBorder(Palette.track, style: StrokeStyle(lineWidth: 2, dash: [3, 3])); case .open: s.strokeBorder(.primary, lineWidth: 2); case .none: s.fill(.clear) } }.frame(minWidth: 24, maxWidth: 44, minHeight: 22, maxHeight: 22)
    }
}
