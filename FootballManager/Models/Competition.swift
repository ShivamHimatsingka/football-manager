import Foundation

struct Fixture: Codable, Identifiable {
    var id: Int
    var season: Int
    var division: Int      // 1, 2 = league, 9 = domestic cup, 0 = friendly
    var round: Int
    var date: GameDate
    var home: Int
    var away: Int
    var hg: Int = 0
    var ag: Int = 0
    var played = false
    var attendance = 0
    var pensWinner: Int? = nil     // cup ties level after extra time
    var isFriendly: Bool { division == 0 }
    var isCup: Bool { division == 9 || division == 8 }
    var isContinental: Bool { division == 8 }
    var isLeague: Bool { division == 1 || division == 2 }
    func involves(_ c: Int) -> Bool { home == c || away == c }
    func result(for c: Int) -> String {
        guard played else { return "-" }
        let (f, a) = home == c ? (hg, ag) : (ag, hg)
        return f > a ? "W" : (f == a ? "D" : "L")
    }
}

struct TableRow: Codable, Identifiable {
    var id: Int { clubId }
    var clubId: Int
    var played = 0, won = 0, drawn = 0, lost = 0, gf = 0, ga = 0
    var points: Int { won * 3 + drawn }
    var gd: Int { gf - ga }
}

enum MatchEventType: String, Codable {
    case kickoff, goal, penaltyGoal, penaltyMiss, shotOn, shotOff, save, blocked, corner, foul, yellow, red, offside, injury, sub, halftime, fulltime, chance, note
    var icon: String {
        switch self {
        case .goal, .penaltyGoal: return "soccerball"
        case .yellow: return "square.fill"
        case .red: return "square.fill"
        case .sub: return "arrow.left.arrow.right"
        case .injury: return "cross.case.fill"
        case .save: return "hand.raised.fill"
        case .corner: return "flag.fill"
        case .offside: return "flag.slash"
        case .halftime, .fulltime, .kickoff: return "whistle"
        default: return "circle.fill"
        }
    }
    var isKey: Bool { [.goal, .penaltyGoal, .red, .penaltyMiss].contains(self) }
}

struct MatchEvent: Codable, Identifiable {
    var id: Int
    var minute: Int
    var label: String
    var type: MatchEventType
    var home: Bool
    var playerId: Int
    var otherId: Int = -1
    var text: String
}

struct TeamMatchStats: Codable {
    var possession = 50.0
    var shots = 0, onTarget = 0, passes = 0, passesCompleted = 0, fouls = 0, yellow = 0, red = 0
    var corners = 0, offsides = 0, saves = 0, tackles = 0
    var xg = 0.0
    var passAccuracy: Double { passes > 0 ? Double(passesCompleted) / Double(passes) : 0 }
}

struct PlayerMatchLine: Codable, Identifiable {
    var id: Int
    var name: String
    var pos: Position
    var home: Bool
    var rating: Double
    var goals = 0, assists = 0, shots = 0, yellow = 0, red = 0, minutes = 0, saves = 0
    var started = true
    var injured = false
}

struct MatchReport: Codable, Identifiable {
    var id: Int              // fixture id
    var homeId: Int
    var awayId: Int
    var hg: Int
    var ag: Int
    var events: [MatchEvent]
    var homeStats: TeamMatchStats
    var awayStats: TeamMatchStats
    var lines: [PlayerMatchLine]
    var attendance: Int
    var motm: Int
    var analysis: [String]
    var homeFormation: String
    var awayFormation: String
    var date: GameDate
}

struct TableSnap: Codable, Identifiable {
    var id: Int { clubId }
    var clubId: Int
    var clubName: String
    var pos: Int
    var played: Int, won: Int, drawn: Int, lost: Int, gf: Int, ga: Int, points: Int
}

struct AwardEntry: Codable, Identifiable {
    var id: String { title }
    var title: String
    var playerId: Int
    var playerName: String
    var clubName: String
    var detail: String
}

struct SeasonSummary: Codable, Identifiable {
    var id: Int { season }
    var season: Int
    var champion1: Int
    var runnerUp1: Int
    var champion2: Int
    var runnerUp2: Int
    var promoted: [Int]
    var relegated: [Int]
    var table1: [TableSnap]
    var table2: [TableSnap]
    var awards: [AwardEntry]
    var userClubId: Int
    var userFinish: Int
    var userDivision: Int
    var userObjectivesMet: Int
    var userObjectivesTotal: Int
}

struct RecordEntry: Codable, Identifiable {
    var id: String { key }
    var key: String
    var title: String
    var value: Int
    var text: String
    var season: Int
}

struct Records: Codable {
    var entries: [String: RecordEntry] = [:]
    mutating func consider(key: String, title: String, value: Int, text: String, season: Int, higherIsBetter: Bool = true) {
        if let e = entries[key] {
            if higherIsBetter ? value > e.value : value < e.value {
                entries[key] = RecordEntry(key: key, title: title, value: value, text: text, season: season)
            }
        } else {
            entries[key] = RecordEntry(key: key, title: title, value: value, text: text, season: season)
        }
    }
    var list: [RecordEntry] { entries.values.sorted { $0.title < $1.title } }
}

// MARK: - Table helpers

enum Standings {
    static func table(division: Int, fixtures: [Fixture], clubIds: [Int]) -> [TableRow] {
        var rows: [Int: TableRow] = [:]
        for c in clubIds { rows[c] = TableRow(clubId: c) }
        for f in fixtures where f.played && f.division == division {
            guard rows[f.home] != nil, rows[f.away] != nil else { continue }
            rows[f.home]!.played += 1; rows[f.away]!.played += 1
            rows[f.home]!.gf += f.hg; rows[f.home]!.ga += f.ag
            rows[f.away]!.gf += f.ag; rows[f.away]!.ga += f.hg
            if f.hg > f.ag { rows[f.home]!.won += 1; rows[f.away]!.lost += 1 }
            else if f.hg < f.ag { rows[f.away]!.won += 1; rows[f.home]!.lost += 1 }
            else { rows[f.home]!.drawn += 1; rows[f.away]!.drawn += 1 }
        }
        return rows.values.sorted {
            if $0.points != $1.points { return $0.points > $1.points }
            if $0.gd != $1.gd { return $0.gd > $1.gd }
            if $0.gf != $1.gf { return $0.gf > $1.gf }
            return $0.clubId < $1.clubId
        }
    }
}

// MARK: - Fixture generation (circle method, double round robin)

enum FixtureGenerator {
    /// Returns rounds of (home, away) pairs. Every club plays every other club home and away.
    static func doubleRoundRobin(_ ids: [Int], rng: inout SeededRNG) -> [[(Int, Int)]] {
        var teams = ids
        if teams.count % 2 == 1 { teams.append(-1) }
        // shuffle for variety
        for i in stride(from: teams.count - 1, to: 0, by: -1) { teams.swapAt(i, rng.int(0...i)) }
        let n = teams.count
        var first: [[(Int, Int)]] = []
        var arr = teams
        for r in 0..<(n - 1) {
            var round: [(Int, Int)] = []
            for i in 0..<(n / 2) {
                let a = arr[i], b = arr[n - 1 - i]
                if a == -1 || b == -1 { continue }
                // alternate home/away to balance
                if i == 0 { round.append(r % 2 == 0 ? (a, b) : (b, a)) }
                else { round.append((r + i) % 2 == 0 ? (a, b) : (b, a)) }
            }
            first.append(round)
            let last = arr.removeLast()
            arr.insert(last, at: 1)
        }
        // shuffle order of rounds lightly while keeping structure
        var order = Array(0..<first.count)
        for i in stride(from: order.count - 1, to: 0, by: -1) { order.swapAt(i, rng.int(0...i)) }
        let shuffled = order.map { first[$0] }
        let second = shuffled.map { $0.map { ($0.1, $0.0) } }
        return shuffled + second
    }

    static func firstSaturday(onOrAfter d: GameDate) -> GameDate {
        var x = d
        while x.weekday != 6 { x = x.adding(days: 1) }
        return x
    }
}
