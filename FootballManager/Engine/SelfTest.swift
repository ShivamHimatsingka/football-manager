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

extension SelfTest {
    /// `--simstats`: plays a few hundred matches between random top-flight clubs and prints per-match averages
    /// so the engine can be calibrated against real-world benchmarks.
    static func simStats() {
        var w = WorldGenerator.newWorld(careerName: "Stats", managerName: "Test", startSeason: 2026, clubsPerDivision: 18, difficulty: .normal, seed: 7)
        WorldGenerator.startCareer(&w, clubId: 0)
        let ids = w.clubIds(inDivision: 1)
        var n = 0.0, goals = 0.0, hw = 0.0, dr = 0.0, shots = 0.0, sot = 0.0, corners = 0.0, fouls = 0.0, yel = 0.0, red = 0.0, off = 0.0, pass = 0.0, acc = 0.0, over25 = 0.0, pens = 0.0, subs = 0.0, inj = 0.0, poss = 0.0
        for k in 0..<400 {
            let h = ids[k % ids.count], a = ids[(k * 7 + 3) % ids.count]
            guard h != a else { continue }
            let f = Fixture(id: 90000 + k, season: w.season, division: 1, round: 1, date: w.date, home: h, away: a)
            let e = MatchService.makeEngine(&w, fixture: f, commentary: true)
            while !e.finished { e.autoManage(isHome: true); e.autoManage(isHome: false); e.step() }
            n += 1; goals += Double(e.hg + e.ag); if e.hg > e.ag { hw += 1 } else if e.hg == e.ag { dr += 1 }
            if e.hg + e.ag >= 3 { over25 += 1 }
            let hs = e.home.stats, aS = e.away.stats
            shots += Double(hs.shots + aS.shots); sot += Double(hs.onTarget + aS.onTarget); corners += Double(hs.corners + aS.corners)
            fouls += Double(hs.fouls + aS.fouls); yel += Double(hs.yellow + aS.yellow); red += Double(hs.red + aS.red); off += Double(hs.offsides + aS.offsides)
            pass += Double(hs.passes + aS.passes); acc += hs.passAccuracy + aS.passAccuracy; poss += abs(hs.possession - 50)
            pens += Double(e.events.filter { $0.type == .penaltyGoal || $0.type == .penaltyMiss }.count)
            subs += Double(e.events.filter { $0.type == .sub }.count); inj += Double(e.events.filter { $0.type == .injury }.count)
        }
        func f(_ x: Double) -> String { String(format: "%.2f", x / n) }
        print("matches \(Int(n))  goals/game \(f(goals))  home win \(f(hw * 100))%  draw \(f(dr * 100))%  3+ goals \(f(over25 * 100))%")
        print("shots \(f(shots))  on target \(f(sot))  corners \(f(corners))  fouls \(f(fouls))  yellows \(f(yel))  reds \(f(red))  offsides \(f(off))")
        print("passes \(f(pass))  pass acc \(f(acc / 2 * 100))%  |possession-50| \(f(poss))  penalties \(f(pens))  subs \(f(subs))  injuries \(f(inj))")
        print("Benchmarks (top-flight): goals 2.7  home win 44%  draw 25%  shots 25  on target 8.5  corners 10  fouls 22  yellows 3.6  reds 0.12  offsides 3.8  passes ~850  acc 83%  penalties 0.3  subs 8")
    }
}

extension SelfTest {
    /// `--perf`: times the pieces of a simulated day in the real-clubs world.
    static func perf() {
        guard var w = RealWorld.newWorld(careerName: "P", managerName: "t", difficulty: .normal, seed: 3) else { print("no data"); return }
        WorldGenerator.startCareer(&w, clubId: 3)
        func t(_ name: String, _ f: () -> Void) -> Double { let s = Date(); f(); return Date().timeIntervalSince(s) }
        var acc: [String: Double] = [:]
        let start = Dictionary(uniqueKeysWithValues: w.players.dict.values.map { ($0.id, $0.overall) })
        for day in 0..<45 {
            if day % 15 == 14 {
                let ds = w.players.dict.values.compactMap { p in start[p.id].map { p.overall - $0 } }
                let up = ds.filter { $0 >= 3 }.count
                print("day \(day + 1): mean drift \(String(format: "%.2f", Double(ds.reduce(0, +)) / Double(max(1, ds.count)))), +3 or more: \(up), max \(ds.max() ?? 0)")
            }
            acc["devDaily", default: 0] += t("d") { Development.daily(&w) }
            acc["userBids", default: 0] += t("b") { TransferEngine.processUserBids(&w) }
            acc["offers", default: 0] += t("o") { TransferEngine.generateOffersForUser(&w) }
            acc["aiDaily", default: 0] += t("a") { TransferEngine.aiDaily(&w) }
            acc["instal", default: 0] += t("i") { TransferEngine.processInstalments(&w) }
            acc["finishDay", default: 0] += t("f") { _ = GameEngine.finishDay(&w) }
        }
        for (k, v) in acc.sorted(by: { $0.value > $1.value }) { print(String(format: "%@ %.2fs", k, v)) }
        print("transfers in 45 days:", w.transfers.count, "mid-window; domestic:", w.transfers.filter { w.club($0.to).division <= 2 }.count)
    }
}
