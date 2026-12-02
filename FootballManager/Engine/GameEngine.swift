import Foundation

enum SeasonEngine {
    static func scheduleSeason(_ w: inout World) {
        w.fixtures = []
        w.prizePaid = false
        w.seasonEnded = false
        let seasonStart = GameDate(w.season, 8, 8)
        let midSeason = w.date > seasonStart
        let start = midSeason ? FixtureGenerator.firstSaturday(onOrAfter: w.date.adding(days: 3)) : FixtureGenerator.firstSaturday(onOrAfter: seasonStart)
        for d in [1, 2] {
            let rounds = FixtureGenerator.doubleRoundRobin(w.clubIds(inDivision: d), rng: &w.rng)
            // 38 match weeks fit between August and May; longer leagues (e.g. 46 rounds) add midweek rounds
            let total = rounds.count, weeks = min(total, 38)
            var lastWeek = -1
            for (r, pairs) in rounds.enumerated() {
                let wk = midSeason ? r / 2 : Int(Double(r) * Double(weeks) / Double(total))
                let extra = (!midSeason && wk >= weeks / 2) ? 14 : 0
                let date = midSeason ? start.adding(days: (r / 2) * 7 + (r % 2) * 4) : start.adding(days: wk * 7 + extra + (wk == lastWeek ? 4 : 0))
                lastWeek = wk
                for (h, a) in pairs {
                    w.fixtures.append(Fixture(id: w.nextFixtureId, season: w.season, division: d, round: r + 1, date: date, home: h, away: a))
                    w.nextFixtureId += 1
                }
            }
        }
        CupEngine.schedule(&w)
        CupEngine.scheduleContinental(&w, qualifiers: w.lastTopFour, announce: w.userClubId >= 0 && w.lastTopFour != nil)
        // pre-season friendlies
        for week in 0..<(midSeason ? 0 : 2) {
            var ids = w.clubs.all.filter { $0.division <= 2 }.map { $0.id }
            for i in stride(from: ids.count - 1, to: 0, by: -1) { ids.swapAt(i, w.rng.int(0...i)) }
            let date = GameDate(w.season, 7, 15 + week * 7)
            let d = date.weekday == 6 ? date : date.adding(days: (6 - date.weekday + 7) % 7)
            var k = 0
            while k + 1 < ids.count {
                w.fixtures.append(Fixture(id: w.nextFixtureId, season: w.season, division: 0, round: week + 1, date: d, home: ids[k], away: ids[k + 1]))
                w.nextFixtureId += 1; k += 2
            }
        }
        w.fixtures.sort { $0.date < $1.date }
    }

    static func lastLeagueDate(_ w: World) -> GameDate { w.fixtures.filter { $0.isLeague }.map { $0.date }.max() ?? w.date }

    /// Pays prize money and finishes the league competition once the last fixture is played.
    static func finishLeague(_ w: inout World) {
        w.prizePaid = true
        let n = w.clubsPerDivision
        for d in [1, 2] {
            let table = w.table(d)
            for (i, row) in table.enumerated() {
                let pos = i + 1
                let prize: Int
                if d == 1 { prize = (table.count - pos + 1) * 450_000 + (pos == 1 ? 3_000_000 : 0) }
                else { prize = (table.count - pos + 1) * 80_000 + (pos <= BoardEngine.promotionSlots(n) ? 500_000 : 0) }
                Fin.post(&w, row.clubId, .prizeMoney, Int(Double(prize) * w.incomeFactor(row.clubId)), "League prize money (\(pos)\(BoardEngine.ordinal(pos)))")
            }
        }
        let t1 = w.table(1)
        if let champ = t1.first {
            News.post(&w, .league, "\(w.clubName(champ.clubId)) crowned champions!", "\(w.clubName(champ.clubId)) win the \(w.leagueName(1)) title with \(champ.points) points.", [champ.clubId], importance: 3)
            if champ.clubId == w.userClubId { Inbox.send(&w, .competition, "League", "Champions!", "Congratulations! You have won the \(w.leagueName(1)) title with \(champ.points) points.") }
        }
    }

    static func awards(_ w: inout World) -> [AwardEntry] {
        var out: [AwardEntry] = []
        let all = w.players.dict.values.filter { !$0.retired && $0.clubId >= 0 }
        if let g = all.max(by: { $0.stats.goals < $1.stats.goals }), g.stats.goals > 0 {
            out.append(AwardEntry(title: "Golden Boot", playerId: g.id, playerName: g.name, clubName: w.clubName(g.clubId), detail: "\(g.stats.goals) goals"))
        }
        if let a = all.max(by: { $0.stats.assists < $1.stats.assists }), a.stats.assists > 0 {
            out.append(AwardEntry(title: "Playmaker Award", playerId: a.id, playerName: a.name, clubName: w.clubName(a.clubId), detail: "\(a.stats.assists) assists"))
        }
        let rated = all.filter { $0.stats.apps >= max(10, w.clubsPerDivision) }
        if let b = rated.max(by: { $0.stats.avgRating + Double($0.stats.goals) * 0.01 < $1.stats.avgRating + Double($1.stats.goals) * 0.01 }) {
            out.append(AwardEntry(title: "Player of the Season", playerId: b.id, playerName: b.name, clubName: w.clubName(b.clubId), detail: "Avg rating \(Fmt.dec(b.stats.avgRating, 2))"))
        }
        if let y = rated.filter({ $0.age(on: w.date) <= 21 }).max(by: { $0.stats.avgRating < $1.stats.avgRating }) {
            out.append(AwardEntry(title: "Young Player of the Season", playerId: y.id, playerName: y.name, clubName: w.clubName(y.clubId), detail: "Avg rating \(Fmt.dec(y.stats.avgRating, 2))"))
        }
        if let k = all.filter({ $0.position == .GK }).max(by: { $0.stats.cleanSheets < $1.stats.cleanSheets }), k.stats.cleanSheets > 0 {
            out.append(AwardEntry(title: "Golden Glove", playerId: k.id, playerName: k.name, clubName: w.clubName(k.clubId), detail: "\(k.stats.cleanSheets) clean sheets"))
        }
        return out
    }

    static func ceremony(_ w: inout World) {
        let a = awards(&w)
        for x in a { News.post(&w, .award, "\(x.title): \(x.playerName)", "\(x.playerName) of \(x.clubName) wins the \(x.title) (\(x.detail)).", [], importance: 2) }
        let txt = a.map { "\($0.title): \($0.playerName) (\($0.clubName)) – \($0.detail)" }.joined(separator: "\n")
        Inbox.send(&w, .competition, "League", "Season awards ceremony", txt.isEmpty ? "No awards this season." : txt)
        w.pendingAwards = a
    }

    /// Runs on 30 June: records history, promotion/relegation, rolls the world into the new season.
    static func rollover(_ w: inout World) {
        let n = w.clubsPerDivision
        let slots = BoardEngine.relegationSlots(n)
        let t1 = w.table(1), t2 = w.table(2)
        w.lastTopFour = t1.prefix(4).map { $0.clubId }
        func snap(_ t: [TableRow]) -> [TableSnap] {
            t.enumerated().map { TableSnap(clubId: $1.clubId, clubName: w.clubName($1.clubId), pos: $0 + 1, played: $1.played, won: $1.won, drawn: $1.drawn, lost: $1.lost, gf: $1.gf, ga: $1.ga, points: $1.points) }
        }
        let relegated = Array(t1.suffix(slots).map { $0.clubId })
        let promoted = Array(t2.prefix(slots).map { $0.clubId })
        var positions: [Int: Int] = [:], wins: [Int: Int] = [:], pts: [Int: Int] = [:]
        for (i, r) in t1.enumerated() { positions[r.clubId] = i + 1; wins[r.clubId] = r.won; pts[r.clubId] = r.points }
        for (i, r) in t2.enumerated() { positions[r.clubId] = i + 1; wins[r.clubId] = r.won; pts[r.clubId] = r.points }
        let uid = w.userClubId
        let upos = positions[uid] ?? 1
        let (met, tot) = BoardEngine.seasonReview(&w, pos: upos)
        var ms = w.managerStats ?? ManagerStats()
        if upos == 1 && w.club(uid).division == 1 { ms.titles += 1 }
        if promoted.contains(uid) { ms.promotions += 1 }
        w.managerStats = ms
        SponsorEngine.seasonEndBonuses(&w, pos: positions, promoted: Set(promoted), relegatedSet: Set(relegated), wins: wins, points: pts)
        let awardsList = w.pendingAwards.isEmpty ? awards(&w) : w.pendingAwards
        w.history.append(SeasonSummary(season: w.season, champion1: t1.first?.clubId ?? 0, runnerUp1: t1.dropFirst().first?.clubId ?? 0, champion2: t2.first?.clubId ?? 0, runnerUp2: t2.dropFirst().first?.clubId ?? 0,
                                       promoted: promoted, relegated: relegated, table1: snap(t1), table2: snap(t2), awards: awardsList, userClubId: uid, userFinish: upos,
                                       userDivision: w.club(uid).division, userObjectivesMet: met, userObjectivesTotal: tot))
        w.pendingAwards = []
        // records
        for r in t1 + t2 {
            let nm = w.clubName(r.clubId)
            w.records.consider(key: "pts", title: "Most points in a season", value: r.points, text: nm, season: w.season)
            w.records.consider(key: "gf", title: "Most goals in a season", value: r.gf, text: nm, season: w.season)
            w.records.consider(key: "ga", title: "Fewest goals conceded", value: r.ga, text: nm, season: w.season, higherIsBetter: false)
        }
        // club bookkeeping
        if let c1 = t1.first { w.clubs[c1.clubId]!.titles += 1; w.clubs[c1.clubId]!.honours.append(Honour(season: w.season, tier: 1, title: "\(w.leagueName(1)) Champions")) }
        if let c2 = t2.first { w.clubs[c2.clubId]!.honours.append(Honour(season: w.season, tier: 2, title: "\(w.leagueName(2)) Champions")) }
        for (cid, p) in positions {
            w.clubs[cid]!.lastSeasonPosition = p
            w.clubs[cid]!.bestFinish = min(w.club(cid).bestFinish, p + (w.club(cid).division == 2 ? 100 : 0))
            w.clubs[cid]!.lastSeasonProfit = w.club(cid).balance - w.club(cid).seasonStartBalance
        }
        // promotion/relegation
        for id in relegated { w.clubs[id]!.division = 2 }
        for id in promoted { w.clubs[id]!.division = 1 }
        for id in promoted { News.post(&w, .league, "\(w.clubName(id)) promoted to \(w.leagueName(1))", "\(w.clubName(id)) earn a place in the top flight.", [id], importance: 2) }
        for id in relegated { News.post(&w, .league, "\(w.clubName(id)) relegated", "\(w.clubName(id)) drop down to the \(w.leagueName(2)).", [id], importance: 2) }
        if promoted.contains(uid) { Inbox.send(&w, .competition, "League", "Promotion!", "Your club has been promoted to the \(w.leagueName(1)). Broadcasting and prize income will rise.") }
        if relegated.contains(uid) { Inbox.send(&w, .competition, "League", "Relegation", "Your club has been relegated to the \(w.leagueName(2)). Expect lower revenue next season.", urgent: true) }
        // reputation drift
        for c in w.clubs.all {
            var cc = c
            let p = positions[c.id] ?? 1
            let d = cc.division
            let delta = (d == 1 ? 1 : 0) + (promoted.contains(c.id) ? 2 : 0) - (relegated.contains(c.id) ? 3 : 0) + (p <= 3 ? 1 : 0) - (p > n - 3 ? 1 : 0)
            cc.reputation = clamp(cc.reputation + delta, 15, 99)
            cc.fanbase = Int(Double(cc.fanbase) * (1 + Double(delta) * 0.01))
            w.clubs[c.id] = cc
        }
        // players & contracts
        TransferEngine.expireContracts(&w)
        Development.rollOver(&w)
        // new season
        w.season += 1
        w.date = GameDate(w.season, 7, 1)
        Development.youthIntake(&w)
        TransferEngine.refillStaff(&w)
        let ratings = w.teamRatings()
        for c in w.clubs.all {
            var cc = c
            let profit = cc.lastSeasonProfit
            // board adjusts budgets
            let wb = w.wageBill(cc.id) + w.staffWageBill(cc.id)
            cc.wageBudget = max(Int(Double(wb) * 1.08), cc.wageBudget + (profit > 0 ? profit / 200 : profit / 100))
            cc.transferBudget = max(0, cc.transferBudget + max(profit, -cc.transferBudget) / 3 + Int(Double(Fin.annualBroadcast(w, cc)) * 0.08))
            if cc.balance < 0 { cc.transferBudget = min(cc.transferBudget, 200_000) }
            cc.seasonStartBalance = cc.balance
            cc.seasonTicketHolders = Int(Double(cc.avgAttendance) * 0.55)
            cc.form = []
            w.clubs[c.id] = cc
            if c.id != uid { BoardEngine.setObjectives(&w, clubId: c.id, ratings: ratings) }
            if c.id != uid { AIManager.autoPickLineup(&w, clubId: c.id) }
            // season tickets income
            let st = Int(Double(cc.seasonTicketHolders * cc.ticketPrice * (n - 1)) * 0.9 * w.incomeFactor(cc.id))
            Fin.post(&w, c.id, .seasonTickets, st, "Season ticket sales \(Fmt.season(w.season))")
        }
        BoardEngine.setObjectives(&w, clubId: uid)
        // expired contracts can leave a club without a keeper or full lines: top them up before the new season starts
        TransferEngine.ensureBalance(&w)
        for pid in w.players.dict.keys { w.players[pid]!.stats = PlayerStats(); w.players[pid]!.fitness = 100 }
        Development.trimSquads(&w)
        TransferEngine.ensureBalance(&w)
        scheduleSeason(&w)
        w.reports = []
        let oc = w.club(uid)
        Inbox.send(&w, .board, oc.board.ownerName + " (Board)", "New season objectives",
                   "Objectives for \(Fmt.season(w.season)):\n" + oc.board.objectives.map { "• " + $0.text }.joined(separator: "\n") + "\n\nBudgets: transfers \(Fmt.money(oc.transferBudget)), wages \(Fmt.money(oc.wageBudget))/week.")
        Inbox.send(&w, .general, "Club Secretary", "Welcome to \(Fmt.season(w.season))", "A new season begins. Pre-season friendlies are scheduled for the second half of July. The transfer window is open until 31 August.")
        w.seasonEnded = false
        w.matchesPlayedByUserSeasonStart = w.matchesPlayedByUser
        // success attracts job offers from bigger clubs
        if met == tot && tot > 0 && w.phase == .active {
            let myRep = w.club(uid).reputation
            let cands = w.clubs.all.filter { $0.id != uid && $0.division <= 2 && $0.reputation > myRep + 3 && $0.reputation <= myRep + 30 }
            if !cands.isEmpty && w.rng.chance(0.6) {
                let c = w.rng.pick(cands)
                Inbox.send(&w, .board, c.board.ownerName + " (" + c.name + ")", "Job offer from \(c.name)", "Following your success at \(w.club(uid).name), \(c.name) (\(w.leagueName(c.division)), reputation \(c.reputation)) would like to appoint you as manager. You can accept now or stay where you are.", action: .jobOffer(c.id))
                News.post(&w, .club, "\(c.name) approach \(w.managerName)", "\(c.name) are said to be interested in appointing \(w.managerName).", [c.id, uid])
            }
        }
    }
}

// MARK: - Day processing

enum DayStop: Equatable { case none, userMatch(Int), dismissed, attention }

enum GameEngine {
    /// Process the current date, then move to the next. Caller must have already played the user's fixture (or `stopsForUserMatch` returns it).
    static func userMatchToday(_ w: World) -> Fixture? { w.todaysUserFixture() }

    @discardableResult
    static func tick(_ w: inout World) -> DayStop {
        if w.phase == .dismissed { return .dismissed }
        if let f = w.todaysUserFixture() { return .userMatch(f.id) }
        let mark = w.nextMessageId - 1
        let stop = finishDay(&w)
        // Stop only for urgent mail that arrived today; an older unread offer shouldn't halt every following day.
        if stop == .attention && !Inbox.needsAttention(w, newerThan: mark) { return .none }
        return stop
    }

    /// Plays all other fixtures today and rolls the date forward.
    static func finishDay(_ w: inout World) -> DayStop {
        // match day
        let today = w.fixtures.filter { $0.date == w.date && !$0.played }
        for f in today { MatchService.simulate(&w, fixtureId: f.id) }
        if !today.isEmpty { afterMatchday(&w, today) }
        CupEngine.advance(&w)
        Development.daily(&w)
        TransferEngine.processUserBids(&w)
        TransferEngine.generateOffersForUser(&w)
        TransferEngine.aiDaily(&w)
        TransferEngine.processInstalments(&w)
        // loans ending
        if w.date.month == 6 && w.date.dayOfMonth == 30 { /* handled in rollover */ }
        let d = w.date
        if d.weekday == 1 { ScoutingEngine.weekly(&w); previewMessage(&w) }
        // season end events
        if !w.prizePaid && w.date > SeasonEngine.lastLeagueDate(w) && w.fixtures.filter({ $0.isLeague }).allSatisfy({ $0.played }) { SeasonEngine.finishLeague(&w) }
        if d.month == 5 && d.dayOfMonth == 25 { SeasonEngine.ceremony(&w) }
        if d.month == 4 && d.dayOfMonth == 1 { TransferEngine.aiRenewals(&w) }
        if d.month == 9 && d.dayOfMonth == 1 || d.month == 2 && d.dayOfMonth == 1 { windowClosedNews(&w) }
        if d.month == 8 && d.dayOfMonth == 31 || d.month == 1 && d.dayOfMonth == 31 { News.post(&w, .transfer, "Transfer window slams shut", "Deadline day is here as clubs complete their final business.", [], importance: 2) }
        if d.dayOfMonth == 1 { monthly(&w) }
        if d.month == 6 && d.dayOfMonth == 30 && w.fixtures.contains(where: { $0.isLeague && $0.played }) {
            SeasonEngine.rollover(&w)
            autosaveCounter(&w)
            return w.phase == .dismissed ? .dismissed : .none
        }
        w.date = w.date.adding(days: 1)
        w.totalDaysPlayed += 1
        autosaveCounter(&w)
        if w.phase == .dismissed { return .dismissed }
        if let f = w.todaysUserFixture() { return .userMatch(f.id) }
        if Inbox.needsAttention(w) { return .attention }
        return .none
    }

    static func autosaveCounter(_ w: inout World) { w.daysSinceAutosave += 1 }

    static func windowClosedNews(_ w: inout World) {
        News.post(&w, .transfer, "Window closed", "The transfer window has now closed. Free agents can still be signed.", [])
    }

    static func monthly(_ w: inout World) {
        Fin.monthly(&w)
        Decisions.monthlyFanPriceEffect(&w)
        SponsorEngine.monthly(&w)
        Development.monthly(&w)
        BoardEngine.aiMonthly(&w)
        TransferEngine.refillStaff(&w)
        TransferEngine.ensureBalance(&w)
        if w.date.month != 7 { BoardEngine.monthlyReview(&w) }
        for c in w.clubs.all where c.id != w.userClubId {
            // AI stat pressure: small chance to list surplus players
            let surplus = w.squad(of: c.id).filter { $0.level != .youth && $0.overall < 52 && $0.age(on: w.date) > 27 }
            for p in surplus.prefix(2) { w.players[p.id]!.transferListed = true }
        }
    }

    static func afterMatchday(_ w: inout World, _ fixtures: [Fixture]) {
        for f in fixtures where f.involves(w.userClubId) { if let ff = w.fixtures.first(where: { $0.id == f.id }) { BoardEngine.afterUserMatch(&w, ff) } }
        // league news on matchday: leader changes
        if let f = fixtures.first(where: { $0.isLeague }) {
            let t = w.table(1)
            if f.round % 5 == 0, let top = t.first, top.played > 0 { News.post(&w, .league, "\(w.clubName(top.clubId)) lead the way after round \(f.round)", "\(w.clubName(top.clubId)) top the \(w.leagueName(1)) with \(top.points) points.", [top.clubId]) }
        }
    }

    static func previewMessage(_ w: inout World) {
        let uid = w.userClubId
        guard let f = w.nextUserFixture(), f.date - w.date <= 7, f.date - w.date >= 5 else { return }
        let opp = f.home == uid ? f.away : f.home
        let o = w.club(opp)
        let pos = w.position(of: opp)
        Inbox.send(&w, .preview, "Assistant Manager", "Preview: \(f.home == uid ? "v" : "at") \(o.name)", "\(f.isFriendly ? "Friendly" : (f.isCup ? w.leagueName(f.division) + " tie" : "League match"))\(w.isDerby(f.home, f.away) ? " (DERBY – the fans expect a win and tempers will run high)" : "") on \(Fmt.dateWithDay(f.date)). \(o.name) are \(f.isFriendly || f.isCup ? "" : "\(pos)\(BoardEngine.ordinal(pos)) in the table and ")strength \(w.teamRating(opp)) vs our \(w.teamRating(uid)). Recent form: \(o.form.suffix(5).joined()). They usually play \(o.manager.preferredFormation.rawValue).", action: .match(f.id))
    }
}
