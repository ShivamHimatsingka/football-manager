import Foundation

/// State of the domestic knockout cup (division code 9): every club in both divisions, single-leg ties, extra time/penalties decided by the engine.
struct CupState: Codable {
    var season: Int
    var totalRounds: Int
    var roundDates: [GameDate]
    var current: Int                 // round currently being played (1-based)
    var byes: [Int]                  // clubs that skipped the preliminary round
    var winner: Int? = nil
    var finalist: Int? = nil
}

enum CupEngine {
    static let division = 9

    static func name(_ country: String?) -> String {
        switch country ?? "" {
        case "England": return "FA Cup"; case "Spain": return "Copa del Rey"; case "Germany": return "DFB-Pokal"; case "Italy": return "Coppa Italia"
        case "France": return "Coupe de France"; case "Netherlands": return "KNVB Beker"; case "Portugal": return "Taça de Portugal"
        case "Scotland": return "Scottish Cup"; case "Belgium": return "Belgian Cup"; case "Turkey": return "Turkish Cup"
        default: return "National Cup"
        }
    }
    static func name(_ w: World) -> String { name(w.realMode ? w.homeCountry : nil) }

    static func roundName(_ r: Int, total: Int) -> String {
        let left = total - r
        switch left { case 0: return "Final"; case 1: return "Semi-final"; case 2: return "Quarter-final"; case 3: return "Round of 16"; default: return "Round \(r)" }
    }

    private static func tuesday(onOrAfter d: GameDate) -> GameDate { d.adding(days: (2 - d.weekday + 7) % 7) }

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
        draw(&w, clubs: pool, round: 1)
    }

    private static func draw(_ w: inout World, clubs: [Int], round: Int) {
        guard let st = w.cup, round <= st.totalRounds else { return }
        var ids = clubs
        for i in stride(from: ids.count - 1, to: 0, by: -1) { ids.swapAt(i, w.rng.int(0...i)) }
        var k = 0
        while k + 1 < ids.count {
            var h = ids[k], a = ids[k + 1]
            if w.rng.chance(0.5) { swap(&h, &a) }
            w.fixtures.append(Fixture(id: w.nextFixtureId, season: w.season, division: division, round: round, date: st.roundDates[round - 1], home: h, away: a))
            w.nextFixtureId += 1; k += 2
        }
        w.fixtures.sort { $0.date < $1.date }
    }

    static func winner(of f: Fixture) -> Int? {
        guard f.played else { return nil }
        if f.hg != f.ag { return f.hg > f.ag ? f.home : f.away }
        return f.pensWinner
    }

    /// Resolves drawn ties and moves the competition on once a round is complete. Cheap: called every match day.
    static func advance(_ w: inout World) {
        guard var st = w.cup, st.winner == nil else { return }
        // decide drawn ties (extra time + penalties)
        for i in w.fixtures.indices where w.fixtures[i].division == division && w.fixtures[i].played && w.fixtures[i].hg == w.fixtures[i].ag && w.fixtures[i].pensWinner == nil {
            let f = w.fixtures[i]
            let diff = Double(w.teamRating(f.home) - w.teamRating(f.away))
            let homeWins = w.rng.chance(clamp(0.5 + diff * 0.012, 0.3, 0.7))
            w.fixtures[i].pensWinner = homeWins ? f.home : f.away
            let win = homeWins ? f.home : f.away, lose = homeWins ? f.away : f.home
            let (a, b) = (w.rng.int(3...5), w.rng.int(1...3))
            if f.involves(w.userClubId) {
                Inbox.send(&w, .competition, name(w), "\(win == w.userClubId ? "Through" : "Out") on penalties", "\(w.clubName(f.home)) \(f.hg)-\(f.ag) \(w.clubName(f.away)) after extra time. \(w.clubName(win)) won \(a)-\(min(b, a - 1)) on penalties and \(win == w.userClubId ? "go into the next round" : "knock us out").")
            }
            _ = lose
        }
        let round = w.fixtures.filter { $0.division == division && $0.round == st.current }
        guard !round.isEmpty, round.allSatisfy({ $0.played }) else { return }
        let winners = round.compactMap { winner(of: $0) }
        let rn = roundName(st.current, total: st.totalRounds)
        for cid in winners {
            let prize = Int(Double(60_000 * st.current * st.current + 80_000) * w.incomeFactor(cid))
            if st.current < st.totalRounds { Fin.post(&w, cid, .prizeMoney, prize, "\(name(w)) \(rn) win") }
        }
        if st.current == st.totalRounds, let f = round.first {
            let champ = winners[0]
            st.winner = champ; st.finalist = champ == f.home ? f.away : f.home
            Fin.post(&w, champ, .prizeMoney, Int(2_500_000 * w.incomeFactor(champ)), "\(name(w)) winners")
            Fin.post(&w, st.finalist!, .prizeMoney, Int(900_000 * w.incomeFactor(st.finalist!)), "\(name(w)) runners-up")
            w.clubs[champ]!.honours.append(Honour(season: w.season, tier: 3, title: name(w) + " Winners"))
            News.post(&w, .league, "\(w.clubName(champ)) win the \(name(w))!", "\(w.clubName(f.home)) \(f.hg)-\(f.ag) \(w.clubName(f.away))\(f.hg == f.ag ? " (on penalties)" : "") in the final.", [f.home, f.away], importance: 3)
            if champ == w.userClubId { Inbox.send(&w, .competition, name(w), "Cup winners!", "You have won the \(name(w)). The board and the fans are delighted.")
                w.clubs[champ]!.fanSatisfaction = clamp(w.club(champ).fanSatisfaction + 10, 5, 100); w.clubs[champ]!.board.confidence = clamp(w.club(champ).board.confidence + 8, 0, 100) }
            w.cup = st
            return
        }
        let next = winners + (st.current == 1 ? st.byes : [])
        st.current += 1
        w.cup = st
        if round.contains(where: { $0.involves(w.userClubId) }) && winners.contains(w.userClubId) {
            Inbox.send(&w, .competition, name(w), "Cup draw: \(roundName(st.current, total: st.totalRounds))", "We are into the \(roundName(st.current, total: st.totalRounds).lowercased()) of the \(name(w)), to be played on \(Fmt.dateWithDay(st.roundDates[st.current - 1])).")
        }
        draw(&w, clubs: next, round: st.current)
    }
}
