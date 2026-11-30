import Foundation

/// Headless verification of the core gameplay loop (run with `--selftest [seasons]`).
enum SelfTest {
    @discardableResult
    static func run(seasons: Int = 3, verbose: Bool = true) -> Bool {
        var failures: [String] = []
        func check(_ c: Bool, _ m: String) { if !c { failures.append(m) }; if verbose { print((c ? "  PASS " : "  FAIL ") + m) } }
        let t0 = Date()
        var w = WorldGenerator.newWorld(careerName: "Test", managerName: "Test Manager", startSeason: 2026, clubsPerDivision: 16, difficulty: .normal, seed: 42)
        WorldGenerator.startCareer(&w, clubId: 20)
        check(w.clubs.count == 32, "32 clubs created")
        check(w.players.count > 1000, "player database populated (\(w.players.count))")
        let n = w.clubsPerDivision
        let d1 = w.fixtures.filter { $0.division == 1 }
        check(d1.count == n * (n - 1), "division 1 fixtures = n(n-1)")
        var pairs = Set<String>()
        for f in d1 { pairs.insert("\(f.home)-\(f.away)") }
        check(pairs.count == d1.count, "every club plays every other home and away")
        check(w.clubs.all.allSatisfy { w.squad(of: $0.id).count >= 30 }, "every squad has >= 30 players")
        // wage vs revenue sanity
        for c in [w.club(0), w.club(10), w.club(20), w.club(31)] {
            let wages = (w.wageBill(c.id) + w.staffWageBill(c.id)) * 52
            let inc = Fin.monthlyIncomeEstimate(w, c) * 12 + c.avgAttendance * c.ticketPrice * (n - 1)
            if verbose { print("  info \(c.name): wages \(Fmt.money(wages)) revenue~\(Fmt.money(inc)) balance \(Fmt.money(c.balance))") }
        }
        // save/load round trip
        if let data = try? SaveManager.encode(w), let w2 = try? SaveManager.decode(data) {
            check(w2.players.count == w.players.count && w2.date == w.date && w2.userClubId == w.userClubId && w2.fixtures.count == w.fixtures.count, "save/load round-trip restores state (\(data.count / 1024) KB)")
        } else { check(false, "save/load round-trip") }

        // user match via live engine path
        var played = 0
        let startSeason = w.season
        var guardDays = 0
        var seasonsDone = 0
        var lastUserTable = 0
        while seasonsDone < seasons && guardDays < 400 * seasons {
            guardDays += 1
            let seasonBefore = w.season
            if w.phase == .dismissed {
                BoardEngine.acceptJob(&w, clubId: w.dismissalOffers.first ?? 0)
            }
            if let f = w.todaysUserFixture() {
                // play through the live engine like the UI does
                let eng = MatchService.makeEngine(&w, fixture: f, commentary: true)
                while !eng.finished { eng.autoManage(isHome: f.home == w.userClubId); eng.autoManage(isHome: f.away == w.userClubId); eng.step() }
                MatchService.apply(&w, fixtureId: f.id, engine: eng)
                played += 1
            }
            // randomly exercise user systems
            if guardDays % 40 == 0 { _ = TransferEngine.submitBid(&w, buyer: w.userClubId, playerId: w.players.all.filter { $0.clubId >= 0 && $0.clubId != w.userClubId && $0.value < 1_000_000 }.first?.id ?? 1, kind: .transfer, fee: 900_000) }
            for m in w.messages where !m.resolved {
                if case .transferOffer(let id) = m.action { _ = TransferEngine.respondToAIOffer(&w, offerId: id, reply: .reject) }
                if case .counterOffer(let id) = m.action { _ = TransferEngine.acceptCounter(&w, offerId: id) }
                if case .sponsorOffer(let id) = m.action { SponsorEngine.accept(&w, offerId: id) }
                if case .boardFunds(let a) = m.action { w.clubs[w.userClubId]!.transferBudget += a }
            }
            for i in w.messages.indices { w.messages[i].resolved = true }
            _ = GameEngine.finishDay(&w)
            if w.season != seasonBefore {
                seasonsDone += 1
                if let h = w.history.last {
                    check(h.table1.count == n && h.table2.count == n, "season \(h.season) tables recorded")
                    check(w.clubIds(inDivision: 1).count == n && w.clubIds(inDivision: 2).count == n, "division sizes preserved after promotion/relegation")
                    check(h.promoted.allSatisfy { w.club($0).division == 1 } && h.relegated.allSatisfy { w.club($0).division == 2 }, "promotion & relegation applied")
                    if verbose { print("  info season \(h.season): champion \(w.clubName(h.champion1)), D2 champion \(w.clubName(h.champion2)); user \(w.userClubName) finished \(h.userFinish)") }
                    lastUserTable = h.table1.first?.points ?? 0
                }
                check(w.fixtures.filter { !$0.isFriendly && $0.division == 1 }.count == n * (n - 1), "new fixtures generated for \(w.season)")
            }
        }
        check(seasonsDone == seasons, "\(seasons) seasons completed (\(startSeason) → \(w.season)) in \(guardDays) days, user matches \(played)")
        check(lastUserTable > 0, "champions accumulate points")
        // consistency
        check(w.players.dict.values.allSatisfy { $0.clubId == -1 || w.clubs[$0.clubId] != nil }, "no player references a missing club")
        check(w.players.dict.values.allSatisfy { $0.overall >= 1 && $0.overall <= 99 }, "ratings within bounds")
        let fin = w.books[w.userClubId]!
        check(!fin.transactions.isEmpty && !fin.monthly.isEmpty, "financial history recorded (\(fin.transactions.count) tx)")
        check(!w.transfers.isEmpty, "AI clubs completed transfers (\(w.transfers.count))")
        check(w.clubs.all.allSatisfy { $0.balance > -500_000_000 }, "no club has runaway negative balance")
        let avgGoals = Double(w.history.isEmpty ? 0 : w.history[0].table1.reduce(0) { $0 + $1.gf }) / Double(max(1, n * (n - 1)))
        check(avgGoals > 1.8 && avgGoals < 4.0, "average goals per game realistic (\(Fmt.dec(avgGoals, 2)))")
        if let data = try? SaveManager.encode(w), let w2 = try? SaveManager.decode(data) {
            check(w2.season == w.season && w2.history.count == w.history.count, "multi-season save/load OK (\(data.count / 1024) KB)")
        }
        if verbose { print(String(format: "  elapsed %.1fs", Date().timeIntervalSince(t0))) }
        if verbose { print(failures.isEmpty ? "SELFTEST PASSED" : "SELFTEST FAILED: \(failures.count)") }
        return failures.isEmpty
    }
}
