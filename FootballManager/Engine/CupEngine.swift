import Foundation

/// State of a knockout competition: the domestic cup (division code 9) or the continental Champions Cup (code 8).
/// Single-leg ties; a draw goes to extra time and penalties.
struct CupState: Codable {
    var season: Int
    var totalRounds: Int
    var roundDates: [GameDate]
    var current: Int                 // round currently being played (1-based)
    var byes: [Int]                  // clubs that skipped the preliminary round
    var winner: Int? = nil
    var finalist: Int? = nil
    var entrants: [Int]? = nil       // everyone who took part (continental: shown in the competition screen)
}

enum CupKind: CaseIterable {
    case domestic, continental
    var code: Int { self == .domestic ? 9 : 8 }
    init?(code: Int) { switch code { case 9: self = .domestic; case 8: self = .continental; default: return nil } }
}

enum CupEngine {
    static let division = 9
    static let continentalDivision = 8
    static let continentalName = "Champions Cup"

    static func name(_ country: String?) -> String {
        switch country ?? "" {
        case "England": return "FA Cup"; case "Spain": return "Copa del Rey"; case "Germany": return "DFB-Pokal"; case "Italy": return "Coppa Italia"
        case "France": return "Coupe de France"; case "Netherlands": return "KNVB Beker"; case "Portugal": return "Taça de Portugal"
        case "Scotland": return "Scottish Cup"; case "Belgium": return "Belgian Cup"; case "Turkey": return "Turkish Cup"
        default: return "National Cup"
        }
    }
    static func name(_ w: World) -> String { name(w.realMode ? w.homeCountry : nil) }
    static func name(_ w: World, _ kind: CupKind) -> String { kind == .domestic ? name(w) : continentalName }

    static func state(_ w: World, _ kind: CupKind) -> CupState? { kind == .domestic ? w.cup : w.continental }
    static func setState(_ w: inout World, _ kind: CupKind, _ s: CupState?) { if kind == .domestic { w.cup = s } else { w.continental = s } }
    /// Round name for a cup fixture of either competition.
    static func roundName(_ w: World, _ f: Fixture) -> String {
        guard let k = CupKind(code: f.division) else { return "Round \(f.round)" }
        return roundName(f.round, total: state(w, k)?.totalRounds ?? f.round)
    }

    static func roundName(_ r: Int, total: Int) -> String {
        let left = total - r
        switch left { case 0: return "Final"; case 1: return "Semi-final"; case 2: return "Quarter-final"; case 3: return "Round of 16"; case 4: return "Round of 32"; default: return "Round \(r)" }
    }

    private static func tuesday(onOrAfter d: GameDate) -> GameDate { d.adding(days: (2 - d.weekday + 7) % 7) }
    private static func wednesday(onOrAfter d: GameDate) -> GameDate { d.adding(days: (3 - d.weekday + 7) % 7) }

    static func schedule(_ w: inout World) {
        w.cup = nil
        let entrants = w.clubs.all.filter { $0.division <= 2 }.map { $0.id }
        guard entrants.count >= 8 else { return }
        var p = 1; while p * 2 <= entrants.count { p *= 2 }
        let prelim = entrants.count > p
        let rounds = Int(log2(Double(p)).rounded()) + (prelim ? 1 : 0)
        // calendar slots from late August to mid May; the last `rounds` slots are used, always on Tuesdays (final: Saturday 16 May)
        let slots = [(8, 25), (9, 22), (10, 27), (12, 8), (1, 12), (2, 16), (3, 16), (4, 20)]
        var dates: [GameDate] = []
        for (m, d) in slots.suffix(max(0, rounds - 1)) { dates.append(tuesday(onOrAfter: GameDate(m >= 8 ? w.season : w.season + 1, m, d))) }
        dates.append(FixtureGenerator.firstSaturday(onOrAfter: GameDate(w.season + 1, 5, 9)))
        while dates.count < rounds { dates.insert(dates[0].adding(days: -28), at: 0) }
        var st = CupState(season: w.season, totalRounds: rounds, roundDates: dates, current: 1, byes: [])
        let ranked = entrants.sorted { w.club($0).reputation < w.club($1).reputation }
        var pool = entrants
        if prelim {
            let m = entrants.count - p
            let playing = Array(ranked.prefix(2 * m))
            st.byes = entrants.filter { !playing.contains($0) }
            pool = playing
        }
        w.cup = st
        draw(&w, .domestic, clubs: pool, round: 1)
    }

    /// Places per country in the Champions Cup besides the manager's own league (which sends its top four).
    static let continentalQuota: [(String, Int)] = [
        ("England", 4), ("Spain", 4), ("Germany", 4), ("Italy", 4), ("France", 4), ("Portugal", 3), ("Netherlands", 3),
        ("Belgium", 2), ("Turkey", 2), ("Scotland", 2), ("Austria", 1), ("Switzerland", 1), ("Greece", 1), ("Denmark", 1),
        ("Czech Republic", 1), ("Croatia", 1), ("Poland", 1), ("Norway", 1), ("Sweden", 1)
    ]

    /// The Champions Cup: 32 clubs (the manager's league top four plus Europe's best from elsewhere), five single-leg midweek rounds, final in late May.
    /// `qualifiers` are the manager's league's top four from last season; the first season uses squad strength and reputation.
    static func scheduleContinental(_ w: inout World, qualifiers: [Int]? = nil, announce: Bool = true) {
        w.continental = nil
        guard w.realMode else { return }   // fictional worlds have no clubs abroad
        let home = w.homeCountry ?? ""
        let ratings = w.teamRatings()
        func strength(_ id: Int) -> Int { w.club(id).reputation + (ratings[id] ?? 50) }
        var ours = (qualifiers ?? []).filter { w.clubs[$0]?.division == 1 }
        if ours.count < 4 {
            let rest = w.clubIds(inDivision: 1).filter { !ours.contains($0) }.sorted { strength($0) > strength($1) }
            ours += rest.prefix(4 - ours.count)
        }
        var field = Array(ours.prefix(4))
        let abroad = w.clubs.all.filter { $0.isAbroad }
        for (country, n) in continentalQuota where country != home {
            let best = abroad.filter { $0.country == country }.map { $0.id }.sorted { strength($0) > strength($1) }
            field += best.prefix(n)
            if field.count >= 32 { break }
        }
        if field.count < 32 {
            let europe = Set(continentalQuota.map { $0.0 })
            field += abroad.filter { europe.contains($0.country ?? "") && !field.contains($0.id) }.map { $0.id }.sorted { strength($0) > strength($1) }.prefix(32 - field.count)
        }
        field = Array(field.prefix(32))
        guard field.count == 32 else { return }
        // Wednesdays (Thursday if a participant already plays that day); final on the last Saturday of May
        func free(_ d: GameDate) -> GameDate {
            let busy = w.fixtures.contains { $0.date == d && (field.contains($0.home) || field.contains($0.away)) }
            return busy ? d.adding(days: 1) : d
        }
        var dates = [(10, 21), (12, 9), (2, 24), (4, 21)].map { m, d in free(wednesday(onOrAfter: GameDate(m >= 8 ? w.season : w.season + 1, m, d))) }
        var final = FixtureGenerator.firstSaturday(onOrAfter: GameDate(w.season + 1, 5, 25))
        if w.fixtures.contains(where: { $0.date == final && $0.division == 1 }) { final = final.adding(days: 7) }
        dates.append(final)
        w.continental = CupState(season: w.season, totalRounds: 5, roundDates: dates, current: 1, byes: [], entrants: field)
        // everyone banks a participation fee
        for id in field { Fin.post(&w, id, .prizeMoney, Int(3_000_000 * w.incomeFactor(id)), "\(continentalName) participation") }
        if announce && field.contains(w.userClubId) { announceQualification(&w) }
        News.post(&w, .league, "\(continentalName) line-up confirmed", "32 clubs from \(Set(field.compactMap { w.clubs[$0]?.country }).count) countries, including \(field.prefix(4).map { w.clubName($0) }.joined(separator: ", ")).", Array(field.prefix(4)), importance: 2)
        draw(&w, .continental, clubs: field, round: 1)
    }

    /// Careers saved before the Champions Cup existed get it if this season's first round is still ahead.
    static func addToOlderSave(_ w: inout World) {
        guard w.realMode, w.continental == nil, w.date < GameDate(w.season, 10, 1), w.date >= GameDate(w.season, 6, 1) else { return }
        scheduleContinental(&w, announce: true)
    }

    static func announceQualification(_ w: inout World) {
        guard let st = w.continental, st.entrants?.contains(w.userClubId) == true, let final = st.roundDates.last else { return }
        Inbox.send(&w, .competition, continentalName, "We're in the \(continentalName)!", "We will face Europe's best this season: 32 clubs, single-leg knockout ties on \(st.roundDates.prefix(4).map { Fmt.date($0) }.joined(separator: ", ")), final on \(Fmt.date(final)). Participation is worth \(Fmt.money(3_000_000)), and every round won pays more.")
    }

    private static func draw(_ w: inout World, _ kind: CupKind, clubs: [Int], round: Int) {
        guard let st = state(w, kind), round <= st.totalRounds else { return }
        var ids = clubs
        for i in stride(from: ids.count - 1, to: 0, by: -1) { ids.swapAt(i, w.rng.int(0...i)) }
        var k = 0
        while k + 1 < ids.count {
            var h = ids[k], a = ids[k + 1]
            if w.rng.chance(0.5) { swap(&h, &a) }
            w.fixtures.append(Fixture(id: w.nextFixtureId, season: w.season, division: kind.code, round: round, date: st.roundDates[round - 1], home: h, away: a))
            w.nextFixtureId += 1; k += 2
        }
        w.fixtures.sort { $0.date < $1.date }
    }

    static func winner(of f: Fixture) -> Int? {
        guard f.played else { return nil }
        if f.hg != f.ag { return f.hg > f.ag ? f.home : f.away }
        return f.pensWinner
    }

    /// Resolves drawn ties and moves each competition on once a round is complete. Cheap: called every match day.
    static func advance(_ w: inout World) {
        for k in CupKind.allCases { advance(&w, k) }
    }

    private static func advance(_ w: inout World, _ kind: CupKind) {
        guard var st = state(w, kind), st.winner == nil else { return }
        let code = kind.code, cname = name(w, kind)
        let big = kind == .continental
        // decide drawn ties (extra time + penalties)
        for i in w.fixtures.indices where w.fixtures[i].division == code && w.fixtures[i].played && w.fixtures[i].hg == w.fixtures[i].ag && w.fixtures[i].pensWinner == nil {
            let f = w.fixtures[i]
            let diff = Double(w.teamRating(f.home) - w.teamRating(f.away))
            let homeWins = w.rng.chance(clamp(0.5 + diff * 0.012, 0.3, 0.7))
            w.fixtures[i].pensWinner = homeWins ? f.home : f.away
            let win = homeWins ? f.home : f.away
            let (a, b) = (w.rng.int(3...5), w.rng.int(1...3))
            if f.involves(w.userClubId) {
                Inbox.send(&w, .competition, cname, "\(win == w.userClubId ? "Through" : "Out") on penalties", "\(w.clubName(f.home)) \(f.hg)-\(f.ag) \(w.clubName(f.away)) after extra time. \(w.clubName(win)) won \(a)-\(min(b, a - 1)) on penalties and \(win == w.userClubId ? "go into the next round" : "knock us out").")
            }
        }
        let round = w.fixtures.filter { $0.division == code && $0.round == st.current }
        guard !round.isEmpty, round.allSatisfy({ $0.played }) else { return }
        let winners = round.compactMap { winner(of: $0) }
        let rn = roundName(st.current, total: st.totalRounds)
        for cid in winners where st.current < st.totalRounds {
            let prize = big ? 2_000_000 * st.current : 60_000 * st.current * st.current + 80_000
            Fin.post(&w, cid, .prizeMoney, Int(Double(prize) * w.incomeFactor(cid)), "\(cname) \(rn) win")
        }
        if st.current == st.totalRounds, let f = round.first {
            let champ = winners[0]
            st.winner = champ; st.finalist = champ == f.home ? f.away : f.home
            Fin.post(&w, champ, .prizeMoney, Int(Double(big ? 15_000_000 : 2_500_000) * w.incomeFactor(champ)), "\(cname) winners")
            Fin.post(&w, st.finalist!, .prizeMoney, Int(Double(big ? 6_000_000 : 900_000) * w.incomeFactor(st.finalist!)), "\(cname) runners-up")
            w.clubs[champ]!.honours.append(Honour(season: w.season, tier: big ? 4 : 3, title: cname + " Winners"))
            if big { w.clubs[champ]!.reputation = clamp(w.club(champ).reputation + 3, 15, 99) }
            News.post(&w, .league, "\(w.clubName(champ)) win the \(cname)!", "\(w.clubName(f.home)) \(f.hg)-\(f.ag) \(w.clubName(f.away))\(f.hg == f.ag ? " (on penalties)" : "") in the final.", [f.home, f.away], importance: 3)
            if champ == w.userClubId {
                Inbox.send(&w, .competition, cname, big ? "Champions of Europe!" : "Cup winners!", big ? "We have won the \(cname), the biggest prize in club football. The board and the fans will never forget this night." : "You have won the \(cname). The board and the fans are delighted.")
                w.clubs[champ]!.fanSatisfaction = clamp(w.club(champ).fanSatisfaction + (big ? 18 : 10), 5, 100)
                w.clubs[champ]!.board.confidence = clamp(w.club(champ).board.confidence + (big ? 15 : 8), 0, 100)
            }
            setState(&w, kind, st)
            return
        }
        let next = winners + (st.current == 1 ? st.byes : [])
        st.current += 1
        setState(&w, kind, st)
        let nextName = roundName(st.current, total: st.totalRounds)
        if round.contains(where: { $0.involves(w.userClubId) }) && winners.contains(w.userClubId) {
            Inbox.send(&w, .competition, cname, "\(cname) draw: \(nextName)", "We are into the \(nextName.lowercased()) of the \(cname), to be played on \(Fmt.dateWithDay(st.roundDates[st.current - 1])).")
        }
        if big && st.current >= 3 {
            News.post(&w, .league, "\(cname): \(nextName.lowercased()) set", "Still in it: \(next.map { w.clubName($0) }.joined(separator: ", ")).", next, importance: st.current >= 4 ? 3 : 2)
        }
        draw(&w, kind, clubs: next, round: st.current)
    }
}
