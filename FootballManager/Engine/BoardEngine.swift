import Foundation

enum BoardEngine {
    static func relegationSlots(_ n: Int) -> Int { n >= 14 ? 3 : (n >= 8 ? 2 : 1) }
    static func promotionSlots(_ n: Int) -> Int { relegationSlots(n) }

    /// Pass `ratings` (from World.teamRatings()) when ranking many clubs: without it every rival's squad is rescanned.
    static func expectedRank(_ w: World, _ clubId: Int, ratings: [Int: Int]? = nil) -> Int {
        let d = w.club(clubId).division
        let ids = w.clubIds(inDivision: d)
        let score = Dictionary(uniqueKeysWithValues: ids.map { ($0, w.club($0).reputation + (ratings?[$0] ?? w.teamRating($0))) })
        let ranked = ids.sorted { score[$0]! > score[$1]! }
        return (ranked.firstIndex(of: clubId) ?? 0) + 1
    }

    static func setObjectives(_ w: inout World, clubId: Int, ratings: [Int: Int]? = nil) {
        let n = w.size(of: w.club(clubId).division)
        let r = expectedRank(w, clubId, ratings: ratings)
        let c = w.club(clubId)
        var objs: [Objective] = []
        func add(_ k: ObjectiveKind, _ t: Int, _ text: String, imp: Bool = true) {
            objs.append(Objective(id: w.nextObjectiveId, kind: k, target: t, text: text, important: imp)); w.nextObjectiveId += 1
        }
        let amb = c.board.ambition > 70 ? 1 : 0
        if c.division == 1 {
            if r == 1 { add(.winLeague, 1, "Win the league title") }
            else if r > n - relegationSlots(n) - 1 { add(.avoidRelegation, n - relegationSlots(n), "Avoid relegation") }
            else { let t = max(2, r - amb); add(.leaguePosition, t, "Finish in the top \(t)") }
        } else {
            let ps = promotionSlots(n)
            if r <= ps { add(.promotion, ps, "Win promotion to the \(w.leagueName(1))") }
            else { let t = max(ps + 1, r - amb); add(.leaguePosition, t, "Finish in the top \(t) of the \(w.leagueName(2))") }
        }
        // Champions Cup clubs get a target for the run (rounds: 1 = round of 32 … 5 = final)
        let inCC = w.continental?.season == w.season ? (w.continental?.entrants?.contains(clubId) ?? false) : (w.lastTopFour?.contains(clubId) ?? false)
        if inCC && c.division == 1 {
            let t = r == 1 ? 4 : (r <= 3 ? 3 : 2)
            add(.continental, t, "Reach the \(CupEngine.continentalName) \(CupEngine.roundName(t, total: 5).lowercased())", imp: false)
        }
        add(.wageBudget, 0, "Keep the wage bill within the board's budget", imp: false)
        w.clubs[clubId]!.board.objectives = objs
    }

    static func evaluate(_ w: World, _ o: Objective, clubId: Int, finalPos: Int) -> Bool {
        let n = w.size(of: w.club(clubId).division)
        switch o.kind {
        case .winLeague: return finalPos == 1
        case .promotion: return finalPos <= promotionSlots(n)
        case .leaguePosition: return finalPos <= o.target
        case .avoidRelegation: return finalPos <= n - relegationSlots(n)
        case .wageBudget: return w.wageBill(clubId) <= Int(Double(w.club(clubId).wageBudget) * 1.05)
        case .profit: return w.club(clubId).balance >= w.club(clubId).seasonStartBalance
        case .youth: return true
        case .continental: return continentalRoundReached(w, clubId) >= o.target
        }
    }

    /// Furthest Champions Cup round the club has reached this season (6 = won it).
    static func continentalRoundReached(_ w: World, _ clubId: Int) -> Int {
        if w.continental?.winner == clubId { return 6 }
        return w.fixtures.filter { $0.isContinental && $0.involves(clubId) }.map { $0.round }.max() ?? 0
    }

    static func afterUserMatch(_ w: inout World, _ f: Fixture) {
        guard f.isLeague || f.isCup else { return }
        let weight = f.isLeague ? 1.0 : (f.isContinental ? 0.8 : 0.5)
        let uid = w.userClubId
        let uh = f.home == uid
        let gf = uh ? f.hg : f.ag, ga = uh ? f.ag : f.hg
        let opp = uh ? f.away : f.home
        let strDiff = Double(w.teamRating(opp) - w.teamRating(uid))
        var d: Double
        if gf > ga { d = 1.4 + max(0, strDiff) * 0.08 }
        else if gf == ga { d = strDiff > 3 ? 0.4 : (strDiff < -3 ? -0.7 : -0.1) }
        else { d = -1.6 - max(0, -strDiff) * 0.08 + (strDiff > 5 ? 0.7 : 0) }
        if d < 0 { d /= w.difficulty.boardPatience * (0.7 + Double(w.club(uid).board.patience) / 100) }
        d *= weight
        w.clubs[uid]!.board.confidence = clamp(w.club(uid).board.confidence + d, 0, 100)
        w.clubs[uid]!.board.fanMood = clamp(w.club(uid).board.fanMood + d * 1.2, 0, 100)
    }

    /// Monthly review of the user's board; returns true if the manager is dismissed.
    static func monthlyReview(_ w: inout World) {
        let uid = w.userClubId
        var c = w.club(uid)
        let pos = w.position(of: uid)
        let objs = c.board.objectives
        var target = w.clubsPerDivision
        for o in objs {
            switch o.kind {
            case .winLeague: target = 1
            case .promotion: target = promotionSlots(w.clubsPerDivision)
            case .leaguePosition, .avoidRelegation: target = o.target
            default: break
            }
        }
        let played = w.userFixtures().filter { $0.played && $0.isLeague }.count
        if played >= 4 {
            let d = pos <= target ? 1.0 : -Double(pos - target) * 0.5 / (w.difficulty.boardPatience)
            c.board.confidence = clamp(c.board.confidence + d, 0, 100)
        }
        if c.balance < 0 { c.board.confidence = clamp(c.board.confidence - 2 / w.difficulty.boardPatience, 0, 100) }
        if w.wageBill(uid) > Int(Double(c.wageBudget) * 1.1) { c.board.confidence = clamp(c.board.confidence - 1, 0, 100) }
        w.clubs[uid] = c
        let conf = c.board.confidence
        let owner = c.board.ownerName + " (Board)"
        let lowLine = 35.0, ultimatum = 22.0, sackLine = 12.0
        if conf < sackLine && played >= 8 {
            dismiss(&w, reason: "The board has lost all confidence in you after a poor run of results.")
            return
        }
        if conf < ultimatum {
            w.clubs[uid]!.board.warnings += 1
            Inbox.send(&w, .board, owner, "Final warning", "Results and performances are unacceptable. Confidence in your management is very low. Improve immediately or the board will act.", urgent: true)
        } else if conf < lowLine {
            w.clubs[uid]!.board.warnings += 1
            Inbox.send(&w, .board, owner, "Board concerns", "The board is concerned about recent form and the club's league position (\(pos)). We expect an improvement.", urgent: true)
        } else if conf > 78 && w.club(uid).balance > 0 && w.rng.chance(0.35) && w.transferWindowOpen {
            let amount = Int(Double(w.club(uid).board.ownerWealth) * 60_000 * (1 + Double(w.club(uid).reputation) / 50))
            Inbox.send(&w, .board, owner, "Additional transfer funds", "The board is delighted with progress and is prepared to add \(Fmt.money(amount)) to your transfer budget.", action: .boardFunds(amount))
        }
        // financial crisis
        if w.club(uid).balance < -(w.wageBill(uid) * 6) {
            Inbox.send(&w, .board, owner, "Financial emergency", "The club's overdraft is out of control. Cut costs and sell players, or face consequences.", urgent: true)
        }
        // keep budgets in line
        var cc = w.club(uid)
        if cc.balance < 0 { cc.transferBudget = min(cc.transferBudget, max(0, cc.transferBudget / 2)) }
        w.clubs[uid] = cc
    }

    static func requestFunds(_ w: inout World) -> String {
        let uid = w.userClubId
        let c = w.club(uid)
        if let last = c.board.lastFundsRequest, w.date - last < 120 { return "You made a request recently. The board wants to wait before reconsidering." }
        w.clubs[uid]!.board.lastFundsRequest = w.date
        let p = (c.board.confidence - 40) / 100 + Double(c.board.ownerWealth) / 250
        if w.rng.chance(clamp(p, 0.05, 0.9)) {
            let amt = Int(Double(c.board.ownerWealth + 20) * 45_000 * (1 + Double(c.reputation) / 60))
            w.clubs[uid]!.transferBudget += amt
            return "The board has approved an extra \(Fmt.money(amt)) for transfers."
        }
        return "The board has declined your request for additional funds."
    }

    static func seasonReview(_ w: inout World, pos: Int) -> (met: Int, total: Int) {
        let uid = w.userClubId
        var met = 0
        var objs = w.club(uid).board.objectives
        for i in objs.indices {
            let ok = evaluate(w, objs[i], clubId: uid, finalPos: pos)
            objs[i].status = ok ? .achieved : .failed
            if ok { met += 1 }
        }
        w.clubs[uid]!.board.objectives = objs
        var conf = w.club(uid).board.confidence
        for o in objs where o.important { conf += o.status == .achieved ? 10 : -12 / w.difficulty.boardPatience }
        w.clubs[uid]!.board.confidence = clamp(conf, 0, 100)
        let owner = w.club(uid).board.ownerName + " (Board)"
        let txt = objs.map { ($0.status == .achieved ? "✓ " : "✗ ") + $0.text }.joined(separator: "\n")
        Inbox.send(&w, .board, owner, "End-of-season review", "Season review for \(Fmt.season(w.season)):\n\n\(txt)\n\nYou finished \(pos)\(ordinal(pos)) in the \(w.leagueName(w.club(uid).division)). Board confidence: \(Int(w.club(uid).board.confidence))%.")
        return (met, objs.count)
    }

    static func ordinal(_ n: Int) -> String {
        if (11...13).contains(n % 100) { return "th" }
        switch n % 10 { case 1: return "st"; case 2: return "nd"; case 3: return "rd"; default: return "th" }
    }

    static func dismiss(_ w: inout World, reason: String) {
        let uid = w.userClubId
        w.phase = .dismissed
        var ms = w.managerStats ?? ManagerStats(); ms.sackings += 1; w.managerStats = ms
        let myRep = w.club(uid).reputation
        let others = w.clubs.all.filter { $0.id != uid && $0.division <= 2 && $0.reputation <= myRep + 4 }.sorted { $0.reputation > $1.reputation }
        var offers = Array(others.prefix(6).map { $0.id })
        if offers.count < 3 { offers = Array(w.clubs.all.filter { $0.id != uid && $0.division <= 2 }.sorted { $0.reputation < $1.reputation }.prefix(5).map { $0.id }) }
        w.dismissalOffers = offers
        News.post(&w, .club, "\(w.managerName) sacked by \(w.club(uid).name)", reason, [uid], importance: 3)
        Inbox.send(&w, .board, w.club(uid).board.ownerName, "You have been dismissed", reason, action: .dismissed, urgent: true)
    }

    static func acceptJob(_ w: inout World, clubId: Int) {
        let old = w.userClubId
        w.phase = .active
        // old club gets a new AI manager
        var oc = w.club(old)
        oc.manager = newManager(&w, rep: oc.reputation)
        oc.autoPick = true
        oc.board.confidence = 60
        w.clubs[old] = oc
        w.userClubId = clubId
        var nc = w.club(clubId)
        nc.manager = ManagerProfile(name: w.managerName, ability: 10, reputation: 40, preferredFormation: nc.tactics.formation, preferredStyle: "Balanced", since: w.date)
        nc.autoPick = false
        nc.board.confidence = 60
        nc.board.warnings = 0
        w.clubs[clubId] = nc
        setObjectives(&w, clubId: clubId)
        Inbox.send(&w, .board, nc.board.ownerName, "Welcome to \(nc.name)", "We are delighted to appoint you as manager. Our objectives this season:\n" + nc.board.objectives.map { "• " + $0.text }.joined(separator: "\n"))
        News.post(&w, .club, "\(w.managerName) takes charge at \(nc.name)", "\(nc.name) have appointed \(w.managerName) as their new manager.", [clubId], importance: 2)
        AIManager.autoPickLineup(&w, clubId: clubId)
    }

    static func newManager(_ w: inout World, rep: Int) -> ManagerProfile {
        let formation = [FormationKind.f433, .f442, .f4231, .f352, .f4141][w.rng.int(0...4)]
        return ManagerProfile(name: WorldGenerator.nameOf(&w.rng), ability: clamp(Int(Double(rep) / 7.0 + w.rng.gauss(2, 2)), 4, 19), reputation: clamp(rep + w.rng.int(-10...10), 5, 99),
                              preferredFormation: formation, preferredStyle: PlayStyle.allCases[w.rng.int(0...5)].rawValue, since: w.date)
    }

    /// AI boards sack managers after sustained underperformance.
    static func aiMonthly(_ w: inout World) {
        var ratings: [Int: Int]?
        for c in w.clubs.all where c.id != w.userClubId {
            let played = w.fixtures.filter { $0.played && $0.isLeague && $0.involves(c.id) }.count
            guard played >= 8, w.date - c.manager.since > 120 else { continue }
            let pos = w.position(of: c.id)
            if ratings == nil { ratings = w.teamRatings() }
            let exp = expectedRank(w, c.id, ratings: ratings)
            if pos - exp >= 6 && w.rng.chance(0.35) {
                let old = c.manager.name
                let nm = newManager(&w, rep: c.reputation)
                w.clubs[c.id]!.manager = nm
                News.post(&w, .club, "\(c.name) sack \(old)", "After a disappointing run (\(pos)\(ordinal(pos)) in the table) \(c.name) have replaced \(old) with \(nm.name).", [c.id], importance: 2)
            }
        }
    }
}
