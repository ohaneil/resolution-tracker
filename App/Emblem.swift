import ResolveDomain
import SwiftUI

/// Original crest artwork, drawn from geometry on a 100-point grid. Wings and crown points build up by tier;
/// chevrons count the division; Legend carries a star.
struct RankEmblem: View {
    let rank: Rank
    var body: some View {
        Canvas { c, size in
            let s = min(size.width, size.height) / 100
            c.translateBy(x: (size.width - 100 * s) / 2, y: (size.height - 100 * s) / 2); c.scaleBy(x: s, y: s)
            c.translateBy(x: 4, y: 5); c.scaleBy(x: 0.92, y: 0.92)
            Crest(tier: rank.tier.rawValue, division: rank.division ?? 0).draw(&c)
        }
        .accessibilityLabel("\(rank.name) emblem")
    }
}

private struct Crest {
    let tier: Int, division: Int
    typealias P = CGPoint
    static let tones: [[Int]] = [[0xFFC08A, 0xD0803E, 0x934D1C, 0x4A230B], [0xFFFFFF, 0xC9D6E2, 0x7F93A6, 0x3A4958], [0xFFF3A6, 0xFFC52E, 0xD18A00, 0x6B3F00], [0xE2FFFB, 0x7FE3DA, 0x2C9C98, 0x0C4A4F],
        [0xE6F5FF, 0x6CC1FF, 0x1B78E6, 0x0A3276], [0xFFD3DC, 0xFF5F7C, 0xC51740, 0x58051F], [0xFFE7B0, 0xFF9A2E, 0xE64A0A, 0x701A00], [0xFFF6C4, 0xFFCF4A, 0xC98A10, 0x2A1A05]]
    static let bodies: [[(Double, Double)]] = [[(0, 16), (27, 21), (27, 54), (0, 84)], [(0, 14), (14, 19), (29, 15), (28, 55), (0, 86)], [(0, 15), (13, 20), (28, 15), (31, 38), (25, 60), (0, 87)], [(0, 14), (12, 20), (29, 14), (32, 38), (25, 61), (0, 88)],
        [(0, 17), (14, 21), (28, 17), (33, 40), (24, 64), (0, 90)], [(0, 17), (14, 21), (28, 17), (34, 41), (24, 65), (0, 91)], [(0, 20), (15, 23), (28, 19), (34, 42), (25, 65), (0, 93)], [(0, 20), (15, 23), (28, 19), (35, 43), (25, 66), (0, 95)]]
    static let wings: [[[Double]]] = [[], [], [[38, 10, 24, 22, 24, 36]], [[43, 8, 24, 20, 26, 34], [42, 33, 27, 34, 26, 48]], [[46, 6, 24, 20, 27, 32], [46, 27, 28, 32, 27, 45]], [[48, 5, 24, 20, 27, 31], [49, 23, 28, 31, 28, 42], [44, 43, 28, 43, 25, 56]],
        [[48, 3, 24, 20, 27, 31], [50, 20, 28, 31, 29, 42], [46, 40, 29, 42, 25, 56]], [[48, 1, 23, 20, 27, 30], [50, 16, 27, 29, 29, 39], [50, 33, 29, 39, 28, 50], [44, 51, 28, 50, 22, 63]]]
    static let crowns: [[[Double]]] = [[], [], [], [], [[0, 3, 7]], [[0, 2, 7]], [[0, 1, 7], [14, 7, 6]], [[0, -1, 8], [15, 4, 7]]]

    /// 0 is the highlight, 1 the deepest shadow.
    func tone(_ t: Double) -> Color {
        let x = max(0, min(2.999, t * 3)), i = Int(x), f = x - Double(i), a = Self.tones[tier][i], b = Self.tones[tier][i + 1]
        func ch(_ s: Int) -> Double { (Double(a >> s & 255) * (1 - f) + Double(b >> s & 255) * f) / 255 }
        return Color(red: ch(16), green: ch(8), blue: ch(0))
    }
    func path(_ p: [P]) -> Path { var q = Path(); q.addLines(p); q.closeSubpath(); return q }

    func draw(_ c: inout GraphicsContext) {
        let edge = tone(1), line = StrokeStyle(lineWidth: 2.6, lineJoin: .round), thin = StrokeStyle(lineWidth: 1.6, lineJoin: .round)
        for w in Self.wings[tier] { for q in [1.0, -1] {
            let tip = P(x: 50 + q * w[0], y: w[1]), a = P(x: 50 + q * w[2], y: w[3]), b = P(x: 50 + q * w[4], y: w[5]), blade = path([tip, a, b])
            c.fill(blade, with: .color(tone(0.5))); c.stroke(blade, with: .color(edge), style: line)
            c.fill(path([tip, a, P(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)]), with: .color(tone(q > 0 ? 0.3 : 0.12)))
        } }
        for k in Self.crowns[tier] { for q in k[0] == 0 ? [1.0] : [1, -1] {
            let x = 50 + q * k[0], spike = path([P(x: x, y: k[1]), P(x: x + k[2], y: 24), P(x: x - k[2], y: 24)])
            c.fill(spike, with: .color(tone(0.5))); c.stroke(spike, with: .color(edge), style: line)
            c.fill(path([P(x: x, y: k[1]), P(x: x, y: 24), P(x: x - k[2], y: 24)]), with: .color(tone(0.12)))
        } }
        let h = Self.bodies[tier], outer = h.map { P(x: 50 + $0.0, y: $0.1) } + h.dropFirst().dropLast().reversed().map { P(x: 50 - $0.0, y: $0.1) }
        let inner = outer.map { P(x: 50 + ($0.x - 50) * 0.76, y: 48 + ($0.y - 48) * 0.76) }
        c.fill(path(outer), with: .color(edge)); c.stroke(path(outer), with: .color(edge), style: line)
        for i in outer.indices {   // bevel, lit from the upper left
            let j = (i + 1) % outer.count, p = outer[i], q = outer[j], n = P(x: q.y - p.y, y: p.x - q.x), lit = (-0.5 * n.x - 0.86 * n.y) / hypot(n.x, n.y)
            c.fill(path([p, q, inner[j], inner[i]]), with: .color(tone(0.5 - lit * 0.5)))
        }
        let legend = tier == 7, plate = Gradient(colors: legend ? [Palette.hex(0x4B4B57), Palette.hex(0x101014)] : [tone(0.55), tone(0.97)])
        c.fill(path(inner), with: .linearGradient(plate, startPoint: P(x: 50, y: 24), endPoint: P(x: 50, y: 84))); c.stroke(path(inner), with: .color(edge), style: thin)
        c.fill(path(inner.filter { $0.x <= 50.01 }), with: .color(.white.opacity(0.13)))
        func metal(_ p: Path) { let r = p.boundingRect; c.fill(p, with: .linearGradient(Gradient(colors: [.white, tone(0.25)]), startPoint: P(x: 50, y: r.minY), endPoint: P(x: 50, y: r.maxY))); c.stroke(p, with: .color(legend ? .black : edge), style: thin) }
        if legend { metal(path((0..<10).map { i in let a = -Double.pi / 2 + Double(i) * .pi / 5, r = i % 2 == 0 ? 17 : 7.4; return P(x: 50 + r * cos(a), y: 50 + r * sin(a)) })) }
        for i in 0..<division {
            let d = Double(division), y = 48 - (d - 1) * 0.8 + (Double(i) - (d - 1) / 2) * (division == 3 ? 10.5 : 12)
            metal(path([P(x: 50, y: y - 8.5), P(x: 65, y: y + 1), P(x: 65, y: y + 8), P(x: 50, y: y - 1), P(x: 35, y: y + 8), P(x: 35, y: y + 1)]))
        }
    }
}

/// Shown once when a new rank is reached. Fades instead of springing when Reduce Motion is on.
struct RankUpView: View {
    let rank: Rank
    let close: () -> Void
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(spacing: 20) {
            RankEmblem(rank: rank).frame(width: 168, height: 168).scaleEffect(shown || reduceMotion ? 1 : 0.6).opacity(shown ? 1 : 0)
            Text(rank.name).font(.largeTitle.bold())
            Text("You reached a new rank by finishing what you planned.").multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).foregroundStyle(Palette.secondary)
            Button("Continue", action: close).buttonStyle(.borderedProminent).controlSize(.large).tint(.primary).foregroundStyle(Palette.paper).keyboardShortcut(.defaultAction)
        }
        .padding(32).frame(maxWidth: 420).presentationDetents([.medium, .large])
        .onAppear { withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.25)) { shown = true } }
    }
}
