import Foundation

enum AIManager {
    /// Fills lineup/bench for a club using its current tactic slots.
    static func autoPickLineup(_ w: inout World, clubId: Int, formation: FormationKind? = nil) {
        guard var club = w.clubs[clubId] else { return }
        if let f = formation { club.tactics.setFormation(f) }
        let (xi, bench) = bestLineup(w, club: club, slots: club.tactics.slots)
        club.lineup = xi
        club.bench = bench
        w.clubs[clubId] = club
    }

    /// After a formation/shape change: keep the players you already chose and re-seat them in the best slots.
    static func refitLineup(_ w: inout World, clubId: Int) {
        guard var club = w.clubs[clubId] else { return }
        let slots = club.tactics.slots
        let current = club.lineup.filter { $0 >= 0 }.compactMap { w.players[$0] }.filter { $0.clubId == clubId && $0.isAvailable(w.date) }
        if current.count < 7 { autoPickLineup(&w, clubId: clubId); return }
        var pairs: [(Double, Int, Int)] = []
        for (si, s) in slots.enumerated() { for p in current { pairs.append((score(p, s.pos) - (s.pos == .GK && p.position != .GK ? 100 : 0), si, p.id)) } }
        pairs.sort { $0.0 > $1.0 }
        var xi = Array(repeating: -1, count: slots.count); var usedSlot = Set<Int>(), used = Set<Int>()
        for (_, si, pid) in pairs where !usedSlot.contains(si) && !used.contains(pid) { xi[si] = pid; usedSlot.insert(si); used.insert(pid) }
        for si in xi.indices where xi[si] == -1 {
            let rest = pool(w, clubId).filter { !used.contains($0.id) }
            if let p = rest.max(by: { score($0, slots[si].pos) < score($1, slots[si].pos) }) { xi[si] = p.id; used.insert(p.id) }
        }
        club.lineup = xi
        club.bench = club.bench.filter { !used.contains($0) && w.players[$0]?.isAvailable(w.date) == true }
        if club.bench.count < 7 { for p in pool(w, clubId).filter({ !used.contains($0.id) && !club.bench.contains($0.id) }).sorted(by: { $0.overall > $1.overall }) where club.bench.count < 7 { club.bench.append(p.id) } }
        w.clubs[clubId] = club
    }

    static func pool(_ w: World, _ clubId: Int) -> [Player] {
        w.players.dict.values.filter { $0.clubId == clubId && $0.isAvailable(w.date) }
    }

    static func score(_ p: Player, _ pos: Position) -> Double {
        p.rating(at: pos) * (0.8 + 0.2 * p.fitness / 100) + (p.sharpness - 60) * 0.02 + (p.morale - 70) * 0.01 - (p.level == .youth ? 1.5 : 0)
    }

    static func bestLineup(_ w: World, club: Club, slots: [TacticSlot]) -> ([Int], [Int]) {
        let players = pool(w, club.id).filter { $0.fitness >= 35 || $0.position == .GK }
        var pairs: [(Double, Int, Int)] = []
        for (si, s) in slots.enumerated() {
            for p in players { pairs.append((score(p, s.pos) - (s.pos == .GK && p.position != .GK ? 100 : 0), si, p.id)) }
        }
        pairs.sort { $0.0 > $1.0 }
        var slotTaken = Set<Int>(), used = Set<Int>()
        var xi = Array(repeating: -1, count: slots.count)
        for (_, si, pid) in pairs where !slotTaken.contains(si) && !used.contains(pid) {
            xi[si] = pid; slotTaken.insert(si); used.insert(pid)
        }
        // fall back for unfilled slots using anyone available (even tired)
        for si in xi.indices where xi[si] == -1 {
            let all = pool(w, club.id).filter { !used.contains($0.id) }
            if let p = all.max(by: { score($0, slots[si].pos) < score($1, slots[si].pos) }) { xi[si] = p.id; used.insert(p.id) }
        }
        var rest = players.filter { !used.contains($0.id) }.sorted { $0.overall > $1.overall }
        var bench: [Int] = []
        func take(_ f: (Player) -> Bool, _ n: Int) {
            for _ in 0..<n { if let i = rest.firstIndex(where: f) { bench.append(rest[i].id); rest.remove(at: i) } }
        }
        take({ $0.position == .GK }, 1)
        take({ $0.position.line == .def }, 2)
        take({ $0.position.line == .mid }, 2)
        take({ $0.position.line == .att }, 2)
        while bench.count < 7, !rest.isEmpty { bench.append(rest.removeFirst().id) }
        return (xi, bench)
    }

    /// Prepare an AI club for a match: pick formation by squad fit, set style vs opponent, pick lineup.
    static func prepareAI(_ w: inout World, clubId: Int, oppId: Int, isHome: Bool) {
        guard var club = w.clubs[clubId] else { return }
        let pref = club.manager.preferredFormation
        var bestF = pref, bestS = -1.0
        for f in [pref, .f433, .f442, .f4231, .f352, .f4141] {
            let (xi, _) = bestLineup(w, club: club, slots: f.slots)
            var s = 0.0
            for (i, pid) in xi.enumerated() { if pid >= 0, let p = w.players[pid] { s += score(p, f.slots[i].pos) } }
            if f == pref { s += 6 }
            if s > bestS { bestS = s; bestF = f }
        }
        let style = PlayStyle(rawValue: club.manager.preferredStyle) ?? .balanced
        club.tactics.applyStyle(style)
        club.tactics.setFormation(bestF)
        let diff = w.teamRating(clubId) - w.teamRating(oppId) + (isHome ? 2 : -2)
        var m = club.tactics.mentality.rawValue
        if diff >= 7 { m += 1 } else if diff <= -7 { m -= 1 }
        club.tactics.mentality = Mentality(rawValue: clamp(m, -2, 2)) ?? .balanced
        w.clubs[clubId] = club
        autoPickLineup(&w, clubId: clubId)
    }

    /// Ensure the user's lineup contains only available players, replacing any who are not.
    static func validateUserLineup(_ w: inout World, clubId: Int) -> Bool {
        guard var club = w.clubs[clubId] else { return false }
        var changed = false
        var used = Set<Int>(club.lineup.filter { $0 >= 0 })
        if club.lineup.count != club.tactics.slots.count { club.lineup = Array(repeating: -1, count: club.tactics.slots.count) }
        for i in club.lineup.indices {
            let ok = club.lineup[i] >= 0 && (w.players[club.lineup[i]]?.isAvailable(w.date) ?? false) && w.players[club.lineup[i]]?.clubId == clubId
            if !ok {
                used.remove(club.lineup[i])
                let cands = pool(w, clubId).filter { !used.contains($0.id) }
                if let p = cands.max(by: { score($0, club.tactics.slots[i].pos) < score($1, club.tactics.slots[i].pos) }) {
                    club.lineup[i] = p.id; used.insert(p.id); changed = true
                }
            }
        }
        club.bench = club.bench.filter { w.players[$0]?.isAvailable(w.date) == true && w.players[$0]?.clubId == clubId && !used.contains($0) }
        if club.bench.count < 5 {
            let rest = pool(w, clubId).filter { !used.contains($0.id) && !club.bench.contains($0.id) }.sorted { $0.overall > $1.overall }
            for p in rest where club.bench.count < 7 { club.bench.append(p.id) }
        }
        w.clubs[clubId] = club
        return changed
    }
}

enum MatchService {
    static func makeTeam(_ w: World, clubId: Int, isHome: Bool) -> MatchTeam {
        let club = w.club(clubId)
        func mp(_ p: Player, _ pos: Position, depth: Double = 0) -> MatchPlayer {
            var m = MatchPlayer(id: p.id, name: p.shortName, slotPos: pos, natural: p.position, attrs: p.attrs, overall: p.overall, fitModifier: p.fit(at: pos),
                        energy: p.fitness, morale: p.morale, sharpness: p.sharpness, form: p.form, instruction: p.instruction, personality: p.personality,
                        injuryProne: p.injuryProne, isHome: isHome)
            m.depthShift = depth; return m
        }
        var pitch: [MatchPlayer] = []
        for (i, pid) in club.lineup.enumerated() where i < club.tactics.slots.count {
            if let p = w.players[pid] { let sl = club.tactics.slots[i]; pitch.append(mp(p, sl.pos, depth: sl.pos == .GK ? 0 : sl.y - sl.pos.coord.y)) }
        }
        let bench = club.bench.compactMap { w.players[$0] }.map { mp($0, $0.position) }
        // a leader wearing the armband steadies the side
        var captainBonus = 0.0
        if let cid = club.tactics.captainId ?? pitch.max(by: { $0.overall < $1.overall })?.id, let cap = pitch.first(where: { $0.id == cid }) {
            switch cap.personality { case .leader: captainBonus = 4; case .determined, .professional: captainBonus = 2; case .temperamental: captainBonus = -2; default: captainBonus = 0.5 }
        }
        return MatchTeam(clubId: clubId, name: club.name, short: club.shortName, colorA: club.colorA, colorB: club.colorB, pitch: pitch, bench: bench,
                         tactics: club.tactics, chemistry: club.chemistry + captainBonus, managerAbility: club.manager.ability, assistantAbility: w.bestStaff(clubId, .assistant))
    }

    static func attendance(_ w: World, fixture f: Fixture) -> Int {
        let h = w.club(f.home), a = w.club(f.away)
        var d = Double(h.avgAttendance) * (1 + Double(a.reputation - 55) * 0.004) * (0.9 + h.fanSatisfaction / 100 * 0.2)
        d *= Decisions.priceDemandFactor(h)
        if f.isFriendly { d *= 0.55 }
        if h.rivals.contains(a.id) { d *= 1.10 }
        if f.isCup { d *= f.isContinental ? 1.15 : 0.9 }   // European nights sell out; early domestic cup rounds don't
        return clamp(Int(d), 500, h.capacity)
    }

    static func makeEngine(_ w: inout World, fixture f: Fixture, commentary: Bool) -> MatchEngine {
        for (cid, opp, home) in [(f.home, f.away, true), (f.away, f.home, false)] {
            if cid == w.userClubId { _ = AIManager.validateUserLineup(&w, clubId: cid) }
            else { AIManager.prepareAI(&w, clubId: cid, oppId: opp, isHome: home) }
        }
        let att = attendance(w, fixture: f)
        let ha = 0.02 + 0.035 * Double(att) / Double(max(w.club(f.home).capacity, 1))
        let seed = w.rng.next()
        let eng = MatchEngine(home: makeTeam(w, clubId: f.home, isHome: true), away: makeTeam(w, clubId: f.away, isHome: false), seed: seed,
                              fixtureId: f.id, attendance: att, homeAdvantage: ha, commentary: commentary)
        if w.isDerby(f.home, f.away) { eng.intensity = 1.3 }   // derbies are fierce: more fouls and cards
        return eng
    }

    /// Simulate an AI-vs-AI (or auto) fixture fully and apply it.
    static func simulate(_ w: inout World, fixtureId: Int) {
        guard let fi = w.fixtures.firstIndex(where: { $0.id == fixtureId }), !w.fixtures[fi].played else { return }
        let f = w.fixtures[fi]
        let keep = f.involves(w.userClubId) || w.simDetail != .quick
        let eng = makeEngine(&w, fixture: f, commentary: keep)
        while !eng.finished {
            let skipUser = false
            eng.autoManage(isHome: true, skipSubs: skipUser && f.home == w.userClubId)
            eng.autoManage(isHome: false, skipSubs: skipUser && f.away == w.userClubId)
            eng.step()
        }
        apply(&w, fixtureId: fixtureId, engine: eng)
    }

    static func apply(_ w: inout World, fixtureId: Int, engine eng: MatchEngine) {
        guard let fi = w.fixtures.firstIndex(where: { $0.id == fixtureId }) else { return }
        var f = w.fixtures[fi]
        if f.played { return }
        let report = eng.buildReport(date: w.date)
        f.hg = eng.hg; f.ag = eng.ag; f.played = true; f.attendance = eng.attendance
        w.fixtures[fi] = f
        let league = !f.isFriendly
        let ratingFor = Dictionary(uniqueKeysWithValues: report.lines.map { ($0.id, $0) })
        var participants = Set<Int>()
        for (isHome, team) in [(true, eng.home), (false, eng.away)] {
            let cid = isHome ? f.home : f.away
            let gf = isHome ? f.hg : f.ag, ga = isHome ? f.ag : f.hg
            for mp in team.allUsed {
                participants.insert(mp.id)
                guard var p = w.players[mp.id], let line = ratingFor[mp.id] else { continue }
                var s = PlayerStats()
                s.apps = 1; s.goals = mp.goals; s.assists = mp.assists; s.yellow = mp.yellow; s.red = mp.red; s.minutes = mp.minutesOn; s.shots = mp.shots
                s.ratingSum = line.rating
                if report.motm == mp.id { s.motm = 1 }
                if mp.conceded == 0 && mp.minutesOn >= 60 && (mp.slotPos.line == .gk || mp.slotPos.line == .def) { s.cleanSheets = 1 }
                if league || true { p.stats.add(s); p.career.add(s) }
                p.fitness = clamp(mp.energy, 20, 100)
                p.sharpness = min(100, p.sharpness + Double(mp.minutesOn) / 90 * 10)
                p.monthMinutes += mp.minutesOn
                p.recentRatings.append(line.rating); if p.recentRatings.count > 6 { p.recentRatings.removeFirst() }
                p.form = p.recentRatings.reduce(0, +) / Double(p.recentRatings.count)
                p.morale = clamp(p.morale + (gf > ga ? 3 : (gf < ga ? -2.5 : 0)) + (line.rating >= 7.5 ? 2 : (line.rating < 5.5 ? -2 : 0)), 5, 100)
                if league {
                    if mp.yellow > 0 { p.yellowAccum += mp.yellow; if p.yellowAccum >= 5 { p.suspended += 1; p.yellowAccum = 0 } }
                    if mp.red > 0 { p.suspended += mp.yellow >= 2 ? 1 : w.rng.int(1...3) }
                }
                if mp.injured && league || (mp.injured && f.isFriendly) {
                    let inj = WorldData.injuries[w.rng.int(0...(WorldData.injuries.count - 1))]
                    let physio = Double(w.bestStaff(cid, .physio)), med = Double(w.club(cid).medicalLevel)
                    let days = max(2, Int(Double(w.rng.int(inj.1...inj.2)) * (1 - physio * 0.012 - med * 0.008)))
                    p.injuredUntil = w.date.adding(days: days); p.injuryName = inj.0
                    if cid == w.userClubId {
                        Inbox.send(&w, .injury, w.bestStaffName(cid, .physio), "Injury: \(p.name)", "\(p.name) has suffered a \(inj.0.lowercased()) and will be out for about \(days) days (back around \(Fmt.date(w.date.adding(days: days)))).", action: .player(p.id), urgent: true)
                    } else if p.overall >= 75 {
                        News.post(&w, .injury, "\(p.name) sidelined with \(inj.0.lowercased())", "\(w.clubName(cid))'s \(p.name) will miss around \(days) days.", [cid])
                    }
                }
                if p.bonusAppsLeft > 0 && s.apps > 0 {
                    p.bonusAppsLeft -= 1
                    if p.bonusAppsLeft == 0 && p.bonusAmount > 0 {
                        Fin.post(&w, cid, .bonuses, -p.bonusAmount, "Appearance bonus for \(p.name)")
                        if p.bonusToClub >= 0 { Fin.post(&w, p.bonusToClub, .transferIncome, p.bonusAmount, "Add-on for \(p.name)") }
                        p.bonusAmount = 0
                    }
                }
                w.players[p.id] = p
            }
            // others serve suspensions in league games
            if league {
                for p in w.players.dict.values where p.clubId == cid && p.suspended > 0 && !participants.contains(p.id) { w.players[p.id]!.suspended -= 1 }
            }
            // club updates
            var c = w.club(cid)
            c.form.append(gf > ga ? "W" : (gf < ga ? "L" : "D")); if c.form.count > 8 { c.form.removeFirst() }
            let xi = Set(team.pitch.map { $0.id } + team.usedSubs.map { $0.id }.prefix(0) + team.sentOff.map { $0.id })
            let overlap = xi.intersection(Set(c.lastXI)).count
            c.chemistry = clamp(c.chemistry + (overlap >= 9 ? 1.2 : (overlap >= 7 ? 0.2 : -1.5)), 20, 100)
            c.lastXI = Array(team.allUsed.filter { $0.started }.map { $0.id })
            if league { c.fanSatisfaction = clamp(c.fanSatisfaction + (gf > ga ? 1.8 : (gf < ga ? -1.6 : -0.2)), 5, 100) }
            w.clubs[cid] = c
        }
        // derby bragging rights: bigger swings in fan mood, morale and board confidence
        if w.isDerby(f.home, f.away) && f.hg != f.ag {
            let win = f.hg > f.ag ? f.home : f.away, lose = f.hg > f.ag ? f.away : f.home
            w.clubs[win]!.fanSatisfaction = clamp(w.club(win).fanSatisfaction + 4, 5, 100)
            w.clubs[lose]!.fanSatisfaction = clamp(w.club(lose).fanSatisfaction - 4, 5, 100)
            for id in w.players.dict.keys {
                guard let cid = w.players[id]?.clubId else { continue }
                if cid == win { w.players[id]!.morale = clamp(w.players[id]!.morale + 4, 5, 100) }
                else if cid == lose { w.players[id]!.morale = clamp(w.players[id]!.morale - 4, 5, 100) }
            }
            for (cid, d) in [(win, 3.0), (lose, -3.0)] where cid == w.userClubId { w.clubs[cid]!.board.confidence = clamp(w.club(cid).board.confidence + d, 0, 100) }
            News.post(&w, .match, "Derby day: \(w.clubName(win)) beat \(w.clubName(lose)) \(max(f.hg, f.ag))-\(min(f.hg, f.ag))", "Bragging rights go to \(w.clubName(win)) in the \(w.clubName(f.home)) v \(w.clubName(f.away)) derby.", [f.home, f.away], importance: 3)
        }
        // income
        let hc = w.club(f.home)
        if f.isFriendly {
            Fin.post(&w, f.home, .friendly, Int(Double(f.attendance) * Double(hc.ticketPrice) * 0.6), "Friendly v \(w.clubName(f.away))")
        } else {
            let paying = max(0, f.attendance - hc.seasonTicketHolders)
            Fin.post(&w, f.home, .tickets, Int(Double(paying * hc.ticketPrice) * w.incomeFactor(f.home)), "Gate receipts v \(w.clubName(f.away))")
            var c = w.club(f.home); c.avgAttendance = Int(Double(c.avgAttendance) * 0.94 + Double(f.attendance) * 0.06); w.clubs[f.home] = c
            // records
            let diff = abs(f.hg - f.ag)
            let winner = f.hg >= f.ag ? f.home : f.away
            w.records.consider(key: "bigwin", title: "Biggest win", value: diff, text: "\(w.clubName(f.home)) \(f.hg)-\(f.ag) \(w.clubName(f.away))", season: w.season)
            w.records.consider(key: "goals", title: "Highest-scoring match", value: f.hg + f.ag, text: "\(w.clubName(f.home)) \(f.hg)-\(f.ag) \(w.clubName(f.away))", season: w.season)
            w.records.consider(key: "att", title: "Record attendance", value: f.attendance, text: "\(w.clubName(f.home)) v \(w.clubName(f.away)) (\(Fmt.grouped(f.attendance)))", season: w.season)
            _ = winner
        }
        // reports
        if f.involves(w.userClubId) || w.simDetail == .full || (w.simDetail == .standard && f.division == w.club(w.userClubId).division) {
            w.reports.append(report)
            if w.reports.count > 120 { w.reports.removeFirst(w.reports.count - 120) }
        }
        if f.involves(w.userClubId) && !f.isFriendly {
            w.matchesPlayedByUser += 1
            var ms = w.managerStats ?? ManagerStats()
            let (gf, ga) = f.home == w.userClubId ? (f.hg, f.ag) : (f.ag, f.hg)
            ms.matches += 1; ms.goalsFor += gf; ms.goalsAgainst += ga
            if gf > ga { ms.wins += 1 } else if gf == ga { ms.draws += 1 } else { ms.losses += 1 }
            w.managerStats = ms
        }
        MatchNews.afterMatch(&w, f, report)
    }
}

enum MatchNews {
    static func afterMatch(_ w: inout World, _ f: Fixture, _ r: MatchReport) {
        let h = w.clubName(f.home), a = w.clubName(f.away)
        if f.involves(w.userClubId) {
            let uh = f.home == w.userClubId
            let (gf, ga) = uh ? (f.hg, f.ag) : (f.ag, f.hg)
            let opp = uh ? a : h
            let res = gf > ga ? "Victory" : (gf == ga ? "Draw" : "Defeat")
            let motm = r.lines.first { $0.id == r.motm }
            var body = "\(h) \(f.hg)-\(f.ag) \(a)\n\n" + r.analysis.joined(separator: " ")
            if let m = motm { body += "\n\nMan of the match: \(m.name) (\(Fmt.dec(m.rating))). " }
            Inbox.send(&w, .result, "Match Report", "\(res) \(gf)-\(ga) v \(opp)", body, action: .match(f.id))
        }
        if f.isFriendly { return }
        let diff = abs(f.hg - f.ag)
        let winner = f.hg > f.ag ? h : a, loser = f.hg > f.ag ? a : h
        let ra = w.club(f.hg > f.ag ? f.home : f.away).reputation, rb = w.club(f.hg > f.ag ? f.away : f.home).reputation
        if diff >= 4 { News.post(&w, .match, "\(winner) thrash \(loser) \(max(f.hg, f.ag))-\(min(f.hg, f.ag))", "A one-sided afternoon in division \(f.division) as \(winner) romped to victory.", [f.home, f.away], importance: 2) }
        else if f.hg != f.ag && ra + 12 < rb { News.post(&w, .match, "Upset! \(winner) beat \(loser)", "\(winner) stunned \(loser) \(max(f.hg, f.ag))-\(min(f.hg, f.ag)).", [f.home, f.away], importance: 2) }
        for l in r.lines where l.goals >= 3 { News.post(&w, .match, "Hat-trick hero \(l.name)", "\(l.name) scored \(l.goals) in \(h) \(f.hg)-\(f.ag) \(a).", [f.home, f.away], importance: 2) }
    }
}
