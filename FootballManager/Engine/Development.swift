import Foundation

enum Development {
    static func daily(_ w: inout World) {
        let date = w.date
        let uid = w.userClubId
        var coachFit: [Int: Double] = [:]
        for id in w.players.dict.keys {
            guard var p = w.players[id], !p.retired else { continue }
            var changed = false
            if p.clubId >= 0 {
                if coachFit[p.clubId] == nil { coachFit[p.clubId] = Double(w.bestStaff(p.clubId, .fitness)) + Double(w.clubs[p.clubId]?.trainingLevel ?? 5) * 0.5 }
            }
            let cf = coachFit[p.clubId] ?? 3
            let intensity = p.clubId == uid ? Double(w.club(uid).trainingIntensity) : 2
            if p.fitness < 100 {
                p.fitness = min(100, p.fitness + 3.2 + Double(p.attrs[.stamina]) / 35 + cf * 0.08 - (intensity - 2) * 0.9)
                changed = true
            }
            if p.sharpness > 35 && w.date.weekday != 6 { p.sharpness = max(35, p.sharpness - 0.35); changed = true }
            if p.morale > 72 { p.morale -= 0.25; changed = true } else if p.morale < 68 { p.morale += 0.25; changed = true }
            if let u = p.injuredUntil, u <= date {
                p.injuredUntil = nil; p.injuryName = nil; p.fitness = min(p.fitness, 75); changed = true
                if p.clubId == uid { Inbox.send(&w, .injury, w.bestStaffName(uid, .physio), "\(p.name) fit again", "\(p.name) has recovered and is available for selection.", action: .player(p.id)) }
            } else if p.injuredUntil == nil && p.clubId >= 0 {
                let risk = 0.00035 * (1 + Double(p.injuryProne) / 10) * (0.5 + intensity * 0.5) * (1.3 - Double(w.clubs[p.clubId]?.medicalLevel ?? 5) / 40)
                if w.rng.chance(risk) {
                    let inj = WorldData.injuries[w.rng.int(0...4)]
                    let days = w.rng.int(inj.1...inj.2)
                    p.injuredUntil = date.adding(days: days); p.injuryName = inj.0 + " (training)"; changed = true
                    if p.clubId == uid { Inbox.send(&w, .injury, w.bestStaffName(uid, .physio), "Training injury: \(p.name)", "\(p.name) picked up a \(inj.0.lowercased()) in training and will miss around \(days) days.", action: .player(p.id), urgent: true) }
                }
            }
            if changed { w.players[id] = p }
        }
    }

    static func weightedAttr(_ p: Player, boost: [Attr], physicalBias: Double, rng: inout SeededRNG) -> Attr {
        let pool: [Attr] = p.position == .GK ? Attr.keeping + [.composure, .decisions] : Attr.outfield
        let wmap = Dictionary(uniqueKeysWithValues: p.position.weights.map { ($0.0, $0.1) })
        let ws: [Double] = pool.map { a in
            var v = (wmap[a] ?? 0.02) + 0.01
            if boost.contains(a) { v *= 2 }
            if Attr.physicalSet.contains(a) { v *= physicalBias }
            return v
        }
        return pool[rng.weighted(ws)]
    }

    static func monthly(_ w: inout World) {
        let date = w.date
        let uid = w.userClubId
        // Competitive games the manager's club played in the month just gone: nobody moans about minutes in pre-season.
        let userGames = w.fixtures.filter { $0.played && ($0.home == uid || $0.away == uid) && ($0.isLeague || $0.isCup) && $0.date.day > date.day - 31 }.count
        for id in w.players.dict.keys {
            guard var p = w.players[id], !p.retired else { continue }
            let age = p.age(on: date)
            let gap = Double(p.potential - p.overall)
            var d: Double
            switch age {
            case ..<22: d = gap * 0.05 * p.growth
            case 22...25: d = gap * 0.032 * p.growth
            case 26...28: d = gap * 0.016
            case 29...31: d = -0.02 + gap * 0.01
            default: d = -0.07 - Double(age - 32) * 0.03
            }
            var boost: [Attr] = []
            if p.clubId >= 0, let c = w.clubs[p.clubId] {
                var m = 0.75 + Double(w.bestStaff(c.id, .coach)) * 0.02 + Double(c.trainingLevel) * 0.012
                if p.position == .GK { m += Double(w.bestStaff(c.id, .gkCoach)) * 0.015 }
                if c.id == uid { m *= [0.8, 1.0, 1.2][clamp(c.trainingIntensity, 1, 3) - 1]; boost = c.trainingFocus.attrs }
                if d > 0 {
                    d *= m
                    if age < 23 { d *= p.monthMinutes > 180 ? 1.15 : 0.88 }
                    if p.personality == .professional || p.personality == .determined { d *= 1.1 }
                    if p.personality == .laidBack { d *= 0.9 }
                } else { d *= (1.15 - Double(w.bestStaff(c.id, .fitness)) * 0.01) }
            } else { d *= 0.5 }
            p.devAccum += d * 6.5 + w.rng.gauss(0, 0.12)
            var guardN = 0
            while p.devAccum >= 1 && guardN < 12 {
                let a = weightedAttr(p, boost: boost, physicalBias: age < 24 ? 1.2 : 0.8, rng: &w.rng)
                p.attrs[a] += 1; p.devAccum -= 1; guardN += 1
            }
            while p.devAccum <= -1 && guardN < 12 {
                let a = weightedAttr(p, boost: [], physicalBias: age > 29 ? 3.0 : 1.0, rng: &w.rng)
                p.attrs[a] -= 1; p.devAccum += 1; guardN += 1
            }
            let oldOvr = p.overall
            p.recalc()
            p.value = Economy.marketValue(p, season: w.season, date: date)
            if p.clubId == uid {
                let expected = p.role.expectedShare * 90 * Double(userGames)
                if userGames >= 3 && !p.isInjured(date) && Double(p.monthMinutes) < expected * 0.35 && p.role.expectedShare >= 0.5 && !p.unhappy && p.personality != .loyal {
                    p.unhappy = true
                    Inbox.send(&w, .complaint, p.name, "\(p.name) unhappy with playing time", "I was promised a bigger role, boss. I'm barely getting any minutes. Either play me or change my squad role.", action: .player(p.id))
                } else if userGames >= 3 && Double(p.monthMinutes) > expected * 0.7 { p.unhappy = false }
                if p.contractEnd <= w.season + 1 && !p.wantsNewContract && date.month >= 8 {
                    p.wantsNewContract = true
                    Inbox.send(&w, .contract, "Club Secretary", "\(p.name): contract expiring", "\(p.name)'s contract expires on 30 June \(p.contractEnd). Open talks now or he'll leave on a free.", action: .renewContract(p.id))
                }
                if p.overall >= oldOvr + 3 { Inbox.send(&w, .staff, w.bestStaffName(uid, .coach), "\(p.name) is progressing", "\(p.name) has improved considerably (now \(p.overall)).", action: .player(p.id)) }
            }
            p.monthMinutes = 0
            w.players[id] = p
        }
    }

    // MARK: - Season rollover for players

    static func rollOver(_ w: inout World) {
        let date = w.date
        for id in w.players.dict.keys {
            guard var p = w.players[id] else { continue }
            if p.stats.apps > 0 || p.clubId >= 0 {
                p.history.append(SeasonLine(season: w.season, clubId: p.clubId, clubName: w.clubName(p.clubId), stats: p.stats, overall: p.overall))
                if p.history.count > 20 { p.history.removeFirst() }
            }
            p.stats = PlayerStats()
            p.yellowAccum = 0
            let age = p.age(on: date)
            if age <= 22 && w.rng.chance(0.12) { p.devAccum += w.rng.range(5, 12) }
            if age <= 22 && w.rng.chance(0.05) { p.potential = max(p.overall, p.potential - w.rng.int(3...8)) }
            if age >= 28 { p.potential = p.overall }
            p.wantsNewContract = false
            // retirement
            let retireAge = p.position == .GK ? 37 : 34
            if age >= retireAge && p.clubId >= -1 {
                let prob = 0.25 + Double(age - retireAge) * 0.25
                if w.rng.chance(prob) || age >= 39 {
                    if p.overall >= 72 { News.post(&w, .club, "\(p.name) announces retirement", "\(p.name) hangs up his boots at \(age) after a career of \(p.career.apps) appearances and \(p.career.goals) goals.", p.clubId >= 0 ? [p.clubId] : [], importance: 2) }
                    if p.clubId == w.userClubId { Inbox.send(&w, .general, "Club Secretary", "\(p.name) retires", "\(p.name) has retired from football at \(age).") }
                    p.retired = true; p.clubId = -1; p.parentClubId = nil
                    if p.career.apps < 60 { w.players.remove(id); continue }
                }
            }
            w.players[id] = p
        }
        // youth graduates, loans return
        for p in w.players.dict.values where !p.retired {
            var q = p
            if q.level == .youth && q.age(on: date) >= 19 { q.level = .reserve; q.role = .backup }
            if let parent = q.parentClubId { q.clubId = parent; q.parentClubId = nil; q.loanEnd = nil }
            w.players[q.id] = q
        }
    }

    static func youthIntake(_ w: inout World) {
        for c in w.clubs.all {
            let head = Double(w.bestStaff(c.id, .youth))
            let count = 3 + c.youthLevel / 6 + Int(head / 8) + w.rng.int(0...2)
            var bestPot = 0, bestName = ""
            var prospects: [Player] = []
            for _ in 0..<count {
                let pos = w.rng.pick(PlayerFactory.squadTemplate)
                let age = w.rng.int(15...17)
                let target = clamp(Int(34 + Double(c.youthLevel) * 1.0 + head * 0.5 + w.rng.gauss(0, 4)), 28, 62)
                var p = PlayerFactory.make(world: &w, position: pos, target: target, age: age, clubId: c.id, level: .youth, nationality: w.rng.chance(0.75) ? (c.country ?? "England") : nil, boost: 6 + Double(c.youthLevel) * 0.45 + head * 0.4)
                p.role = .prospect
                p.contractEnd = w.season + 1 + w.rng.int(2...4)
                p.wage = max(100, p.wage / 3)
                p.value = Economy.marketValue(p, season: w.season, date: w.date)
                w.players[p.id] = p
                prospects.append(p)
                if p.potential > bestPot { bestPot = p.potential; bestName = p.name }
            }
            if c.id == w.userClubId {
                let top = prospects.sorted { $0.potential > $1.potential }.prefix(3).map { "\($0.name) (\($0.position.rawValue), pot. \($0.potential))" }.joined(separator: "\n")
                Inbox.send(&w, .staff, w.bestStaffName(c.id, .youth), "Youth intake \(Fmt.season(w.season))", "This year's academy intake of \(count) players has joined. Highlights:\n\(top)", action: .none)
            } else if bestPot >= 82 {
                News.post(&w, .club, "\(c.name) unearth wonderkid \(bestName)", "\(c.name)'s academy has produced a rare talent in \(bestName).", [c.id])
            }
        }
    }

    /// Keeps AI squads to a sensible size.
    static func trimSquads(_ w: inout World) {
        for c in w.clubs.all where c.id != w.userClubId {
            var squad = w.squad(of: c.id)
            while squad.count > 40 {
                if let worst = squad.filter({ $0.level != .first || $0.overall < 55 }).min(by: { Double($0.overall + $0.potential) < Double($1.overall + $1.potential) }) ?? squad.last {
                    release(&w, worst.id, pay: false)
                    squad.removeAll { $0.id == worst.id }
                } else { break }
            }
        }
    }

    static func release(_ w: inout World, _ pid: Int, pay: Bool) {
        guard var p = w.players[pid] else { return }
        let cid = p.clubId
        if pay && cid >= 0 { Fin.post(&w, cid, .compensation, Economy.releaseCost(p, date: w.date), "Released \(p.name)") }
        p.clubId = -1; p.parentClubId = nil; p.transferListed = false; p.level = .first
        p.wage = Economy.demandedWage(p, club: nil, date: w.date)
        p.contractEnd = w.date.year
        w.players[pid] = p
        if cid >= 0 { removeFromLineups(&w, cid, pid) }
    }

    static func removeFromLineups(_ w: inout World, _ cid: Int, _ pid: Int) {
        guard var c = w.clubs[cid] else { return }
        c.lineup = c.lineup.map { $0 == pid ? -1 : $0 }
        c.bench.removeAll { $0 == pid }
        w.clubs[cid] = c
    }
}
