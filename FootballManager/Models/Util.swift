import Foundation

// MARK: - Seeded RNG (SplitMix64) so the world is reproducible and saveable

struct SeededRNG: Codable, RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func double() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func chance(_ p: Double) -> Bool { double() < p }
    mutating func int(_ r: ClosedRange<Int>) -> Int {
        let span = UInt64(r.upperBound - r.lowerBound + 1)
        return r.lowerBound + Int(next() % span)
    }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * double() }
    mutating func gauss(_ mean: Double = 0, _ sd: Double = 1) -> Double {
        let u1 = max(double(), 1e-12), u2 = double()
        return mean + sd * sqrt(-2 * log(u1)) * cos(2 * .pi * u2)
    }
    mutating func pick<T>(_ a: [T]) -> T { a[int(0...(a.count - 1))] }
    mutating func weighted(_ weights: [Double]) -> Int {
        let total = weights.reduce(0, +)
        if total <= 0 { return int(0...(max(weights.count - 1, 0))) }
        var r = double() * total
        for (i, w) in weights.enumerated() { r -= w; if r <= 0 { return i } }
        return weights.count - 1
    }
}

// MARK: - Game date (civil days since 1970-01-01)

struct GameDate: Codable, Hashable, Comparable, Identifiable {
    var day: Int
    var id: Int { day }
    init(day: Int) { self.day = day }
    init(_ y: Int, _ m: Int, _ d: Int) {
        // days from civil (Howard Hinnant)
        let yy = m <= 2 ? y - 1 : y
        let era = (yy >= 0 ? yy : yy - 399) / 400
        let yoe = yy - era * 400
        let mp = (m + 9) % 12
        let doy = (153 * mp + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        day = era * 146097 + doe - 719468
    }
    var ymd: (y: Int, m: Int, d: Int) {
        let z = day + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (m <= 2 ? y + 1 : y, m, d)
    }
    var year: Int { ymd.y }
    var month: Int { ymd.m }
    var dayOfMonth: Int { ymd.d }
    /// 0 = Sunday
    var weekday: Int { ((day + 4) % 7 + 7) % 7 }
    func adding(days: Int) -> GameDate { GameDate(day: day + days) }
    static func < (a: GameDate, b: GameDate) -> Bool { a.day < b.day }
    static func - (a: GameDate, b: GameDate) -> Int { a.day - b.day }
    var monthKey: Int { year * 12 + (month - 1) }
    static let monthNames = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
    static let weekdayNames = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
    var asDate: Date { Date(timeIntervalSince1970: Double(day) * 86400 + 43200) }
    init(date: Date) { self.init(day: Int(floor(date.timeIntervalSince1970 / 86400))) }
}

// MARK: - Id-keyed table that encodes as an array

struct IDMap<T: Codable & Identifiable>: Codable where T.ID == Int {
    var dict: [Int: T] = [:]
    init() {}
    init(_ items: [T]) { for i in items { dict[i.id] = i } }
    init(from decoder: Decoder) throws {
        let arr = try [T](from: decoder)
        for i in arr { dict[i.id] = i }
    }
    func encode(to encoder: Encoder) throws {
        try Array(dict.values).sorted { $0.id < $1.id }.encode(to: encoder)
    }
    subscript(id: Int) -> T? {
        get { dict[id] }
        set { dict[id] = newValue }
    }
    var all: [T] { Array(dict.values).sorted { $0.id < $1.id } }
    var count: Int { dict.count }
    mutating func remove(_ id: Int) { dict[id] = nil }
}

// MARK: - Formatting

enum DateFormatStyle: String, Codable, CaseIterable, Identifiable {
    case dmy = "DD/MM/YYYY", mdy = "MM/DD/YYYY", long = "D Mon YYYY"
    var id: String { rawValue }
}

enum Currency: String, Codable, CaseIterable, Identifiable {
    case eur = "€", gbp = "£", usd = "$"
    var id: String { rawValue }
}

enum Fmt {
    static var currency: Currency = .eur
    static var dateStyle: DateFormatStyle = .long

    static func money(_ v: Int, compact: Bool = true) -> String {
        let a = abs(v)
        let sign = v < 0 ? "-" : ""
        let s = currency.rawValue
        if !compact { return sign + s + grouped(a) }
        if a >= 1_000_000_000 { return sign + s + String(format: "%.2fB", Double(a) / 1e9) }
        if a >= 1_000_000 { return sign + s + String(format: "%.2fM", Double(a) / 1e6) }
        if a >= 10_000 { return sign + s + String(format: "%.0fK", Double(a) / 1e3) }
        if a >= 1_000 { return sign + s + String(format: "%.1fK", Double(a) / 1e3) }
        return sign + s + "\(a)"
    }
    static func grouped(_ v: Int) -> String {
        let s = String(abs(v)); var out = ""
        for (i, ch) in s.reversed().enumerated() { if i > 0 && i % 3 == 0 { out.append(",") }; out.append(ch) }
        return (v < 0 ? "-" : "") + String(out.reversed())
    }
    static func wage(_ v: Int) -> String { money(v) + " p/w" }
    static func date(_ d: GameDate) -> String {
        let (y, m, dd) = d.ymd
        switch dateStyle {
        case .dmy: return String(format: "%02d/%02d/%04d", dd, m, y)
        case .mdy: return String(format: "%02d/%02d/%04d", m, dd, y)
        case .long: return "\(dd) \(GameDate.monthNames[m - 1]) \(y)"
        }
    }
    static func dateWithDay(_ d: GameDate) -> String { GameDate.weekdayNames[d.weekday] + " " + date(d) }
    static func monthYear(_ key: Int) -> String { "\(GameDate.monthNames[key % 12]) \(key / 12)" }
    static func season(_ s: Int) -> String { "\(s)/\(String(format: "%02d", (s + 1) % 100))" }
    static func pct(_ v: Double) -> String { String(format: "%.0f%%", v * 100) }
    static func dec(_ v: Double, _ n: Int = 1) -> String { String(format: "%.\(n)f", v) }
}

func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
