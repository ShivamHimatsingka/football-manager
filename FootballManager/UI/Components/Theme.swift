import SwiftUI

enum Theme {
    static let accent = Color(red: 0.10, green: 0.60, blue: 0.42)
    static let gold = Color(red: 0.86, green: 0.65, blue: 0.13)
    static let bad = Color(red: 0.84, green: 0.25, blue: 0.25)
    static let good = Color(red: 0.18, green: 0.65, blue: 0.38)
    static let warn = Color(red: 0.92, green: 0.62, blue: 0.12)
    static let panel = Color(nsColor: .controlBackgroundColor)
    static let bg = Color(nsColor: .windowBackgroundColor)
    static let line = Color.primary.opacity(0.08)
    static func ratingColor(_ v: Int) -> Color {
        switch v { case 80...: return Color(red: 0.05, green: 0.55, blue: 0.85); case 70..<80: return good; case 60..<70: return Color(red: 0.55, green: 0.65, blue: 0.15); case 50..<60: return warn; default: return bad }
    }
    static func perfColor(_ r: Double) -> Color {
        switch r { case 8...: return Color(red: 0.05, green: 0.55, blue: 0.85); case 7..<8: return good; case 6..<7: return warn; default: return bad }
    }
    static func color(_ hex: Int) -> Color { Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255) }
}

struct Shield: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: 0.05 * w, y: 0.05 * h)); p.addLine(to: CGPoint(x: 0.95 * w, y: 0.05 * h)); p.addLine(to: CGPoint(x: 0.95 * w, y: 0.55 * h))
        p.addQuadCurve(to: CGPoint(x: 0.5 * w, y: h), control: CGPoint(x: 0.95 * w, y: 0.88 * h))
        p.addQuadCurve(to: CGPoint(x: 0.05 * w, y: 0.55 * h), control: CGPoint(x: 0.05 * w, y: 0.88 * h))
        p.closeSubpath()
        return p
    }
}

enum LogoCache {
    static var cache: [String: NSImage?] = [:]
    static func image(_ name: String) -> NSImage? {
        if let c = cache[name] { return c }
        let u = RealPlayers.photosDir.deletingLastPathComponent().appendingPathComponent("Logos/\(name).png")
        let img = NSImage(contentsOf: u)
        cache[name] = img
        return img
    }
}

struct CrestView: View {
    let club: Club
    var size: CGFloat = 32
    var body: some View {
        if let img = LogoCache.image(club.name) {
            Image(nsImage: img).resizable().scaledToFit().frame(width: size, height: size * 1.1)
        } else { drawn }
    }
    @ViewBuilder var drawn: some View {
        let a = Theme.color(club.colorA), b = Theme.color(club.colorB)
        ZStack {
            Shield().fill(a)
            Group {
                switch club.crestStyle {
                case 1: HStack(spacing: 0) { ForEach(0..<5, id: \.self) { Rectangle().fill($0 % 2 == 0 ? b.opacity(0.9) : Color.clear) } }
                case 2: VStack(spacing: 0) { Color.clear; Rectangle().fill(b.opacity(0.9)).frame(height: size * 0.28); Color.clear }
                case 3: Rectangle().fill(b.opacity(0.85)).rotationEffect(.degrees(35)).frame(width: size * 0.3).offset(x: 0)
                case 4: HStack(spacing: 0) { Color.clear; b.opacity(0.9) }
                default: VStack(spacing: 0) { b.opacity(0.9).frame(height: size * 0.3); Color.clear }
                }
            }.clipShape(Shield())
            Shield().stroke(b, lineWidth: max(1, size * 0.06))
            Text(String(club.shortName.prefix(3))).font(.system(size: size * 0.27, weight: .heavy, design: .rounded))
                .foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 1).offset(y: -size * 0.04)
        }.frame(width: size, height: size * 1.1)
    }
}

struct Panel<Content: View>: View {
    var title: String
    var icon: String? = nil
    var trailing: AnyView? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if let i = icon { Image(systemName: i).foregroundStyle(Theme.accent).font(.system(size: 11, weight: .semibold)) }
                Text(title.uppercased()).font(.system(size: 11, weight: .bold)).tracking(0.8).foregroundStyle(.secondary)
                Spacer()
                if let t = trailing { t }
            }.padding(.horizontal, 12).padding(.vertical, 8)
            Divider().opacity(0.6)
            content.padding(12)
        }
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line))
    }
}

struct RatingBadge: View {
    let value: Int
    var body: some View {
        Text("\(value)").font(.system(size: 12, weight: .bold).monospacedDigit()).foregroundStyle(.white)
            .frame(width: 30, height: 20).background(Theme.ratingColor(value)).clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

struct PerfBadge: View {
    let value: Double
    var body: some View {
        Text(Fmt.dec(value, 1)).font(.system(size: 11, weight: .bold).monospacedDigit()).foregroundStyle(.white)
            .frame(width: 34, height: 18).background(Theme.perfColor(value)).clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

struct PosTag: View {
    let pos: Position
    var body: some View {
        let c: Color = { switch pos.line { case .gk: return .orange; case .def: return .blue; case .mid: return .green; case .att: return .red } }()
        Text(pos.rawValue).font(.system(size: 10, weight: .bold)).foregroundStyle(c).frame(width: 36).padding(.vertical, 2)
            .background(c.opacity(0.14)).clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

struct Pill: View {
    let text: String; var color: Color = .secondary
    var body: some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(color).padding(.horizontal, 6).padding(.vertical, 2).background(color.opacity(0.14)).clipShape(Capsule())
    }
}

struct MeterBar: View {
    let value: Double   // 0...1
    var color: Color = Theme.accent
    var height: CGFloat = 6
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(color).frame(width: max(0, min(1, value)) * g.size.width)
            }
        }.frame(height: height)
    }
}

struct AttrRow: View {
    let label: String; let value: Int
    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 11)).frame(width: 92, alignment: .leading)
            MeterBar(value: Double(value) / 99, color: Theme.ratingColor(value), height: 5)
            Text("\(value)").font(.system(size: 11, weight: .semibold).monospacedDigit()).frame(width: 24, alignment: .trailing)
        }
    }
}

struct FormDots: View {
    let form: [String]
    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(form.suffix(5).enumerated()), id: \.offset) { _, r in
                Text(r).font(.system(size: 9, weight: .bold)).foregroundStyle(.white).frame(width: 16, height: 16)
                    .background(r == "W" ? Theme.good : (r == "D" ? Theme.warn : Theme.bad)).clipShape(RoundedRectangle(cornerRadius: 3))
            }
        }
    }
}

struct StatTile: View {
    let title: String; let value: String; var sub: String? = nil; var color: Color = .primary
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 9, weight: .bold)).tracking(0.6).foregroundStyle(.secondary)
            Text(value).font(.system(size: 18, weight: .semibold).monospacedDigit()).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            if let s = sub { Text(s).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HoverRow<Content: View>: View {
    @State private var hover = false
    var action: (() -> Void)? = nil
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(.vertical, 5).padding(.horizontal, 6).frame(maxWidth: .infinity, alignment: .leading)
            .background(hover ? Color.primary.opacity(0.07) : Color.clear).clipShape(RoundedRectangle(cornerRadius: 4)).contentShape(Rectangle())
            .onHover { hover = $0 }.onTapGesture { action?() }
    }
}

struct ScreenHeader: View {
    let title: String; var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 22, weight: .bold))
            if let s = subtitle { Text(s).font(.system(size: 12)).foregroundStyle(.secondary) }
        }
    }
}

struct EmptyNote: View {
    let text: String
    var body: some View { Text(text).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .center).padding(20) }
}

/// Football pitch with markings; content placed in normalised coordinates (x 0..1 left→right, y 0..1 bottom→top)
struct PitchBackground: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.12, green: 0.45, blue: 0.24), Color(red: 0.10, green: 0.40, blue: 0.21)], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 0) { ForEach(0..<10, id: \.self) { i in Rectangle().fill(i % 2 == 0 ? Color.white.opacity(0.03) : .clear) } }
                Path { p in
                    p.addRect(CGRect(x: 8, y: 8, width: w - 16, height: h - 16))
                    p.move(to: CGPoint(x: 8, y: h / 2)); p.addLine(to: CGPoint(x: w - 8, y: h / 2))
                    p.addEllipse(in: CGRect(x: w / 2 - h * 0.09, y: h / 2 - h * 0.09, width: h * 0.18, height: h * 0.18))
                    p.addRect(CGRect(x: w * 0.22, y: 8, width: w * 0.56, height: h * 0.16))
                    p.addRect(CGRect(x: w * 0.22, y: h - 8 - h * 0.16, width: w * 0.56, height: h * 0.16))
                    p.addRect(CGRect(x: w * 0.38, y: 8, width: w * 0.24, height: h * 0.06))
                    p.addRect(CGRect(x: w * 0.38, y: h - 8 - h * 0.06, width: w * 0.24, height: h * 0.06))
                }.stroke(Color.white.opacity(0.55), lineWidth: 1.2)
            }.clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

extension View {
    func card() -> some View { self.padding(12).background(Theme.panel).clipShape(RoundedRectangle(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line)) }
}
