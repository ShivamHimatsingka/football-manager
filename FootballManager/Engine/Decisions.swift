import Foundation

/// Consequences of the manager's decisions. Every effect scales with how significant the decision is
/// (the player's standing in the squad, the size of a tactical change, the price gap, and so on).
enum Decisions {
    static func standing(_ w: World, _ p: Player) -> Double {
        // 0 (fringe) ... 1 (best player at the club)
        let squad = w.squad(of: p.clubId).filter { $0.level != .youth }
        guard let top = squad.first?.overall, let low = squad.last?.overall, top > low else { return 0.5 }
        return Double(p.overall - low) / Double(top - low)
    }
    static func sensitivity(_ p: Player) -> Double {
        switch p.personality { case .temperamental: return 1.5; case .professional: return 0.6; case .loyal: return 0.8; case .mercenary: return 0.9; case .laidBack: return 0.7; default: return 1.0 }
    }
    static func teamMorale(_ w: inout World, club: Int, _ delta: Double, exceptPlayer: Int = -1) {
        for id in w.players.dict.keys where w.players[id]!.clubId == club && id != exceptPlayer { w.players[id]!.morale = clamp(w.players[id]!.morale + delta, 5, 100) }
    }
    static func note(_ w: inout World, _ subject: String, _ body: String) { Inbox.send(&w, .staff, w.bestStaffName(w.userClubId, .assistant), subject, body) }

    /// Squad role change: promises raise morale, demotions hurt, scaled by the gap and the player's standing.
    static func setRole(_ w: inout World, _ pid: Int, _ role: SquadRole) {
        guard var p = w.players[pid] else { return }
        let gap = role.expectedShare - p.role.expectedShare
        let d = gap * 22 * sensitivity(p) * (0.5 + standing(w, p))
        p.role = role; p.morale = clamp(p.morale + d, 5, 100)
        if gap < -0.3 && standing(w, p) > 0.6 { p.unhappy = true }
        if gap >= 0 { p.unhappy = false }
        w.players[pid] = p
        if abs(d) >= 6 { note(&w, d < 0 ? "\(p.name) unhappy with demotion" : "\(p.name) delighted", "\(p.name)'s morale \(d < 0 ? "dropped" : "rose") by \(Int(abs(d))) after you changed his squad role to \(role.rawValue).") }
    }

    /// Moving a player between first team / reserves / youth.
    static func setLevel(_ w: inout World, _ pid: Int, _ level: SquadLevel) {
        guard var p = w.players[pid], p.level != level else { return }
        let order: [SquadLevel: Int] = [.first: 2, .reserve: 1, .youth: 0]
        let step = Double((order[level] ?? 0) - (order[p.level] ?? 0))
        let d = step * 6 * sensitivity(p) * (0.4 + standing(w, p) * 1.2)
        p.level = level; p.morale = clamp(p.morale + d, 5, 100)
        if level == .first && p.role == .prospect { p.role = .backup }
        w.players[pid] = p
        Development.removeFromLineups(&w, p.clubId, pid)
        if d < -8 { note(&w, "\(p.name) is upset", "Being sent down to the \(level.rawValue.lowercased()) has hit \(p.name) hard (morale \(Int(d))).") }
    }

    /// Transfer/loan listing makes a player feel unwanted.
    static func setListing(_ w: inout World, _ pid: Int, transfer: Bool?, loan: Bool?) {
        guard var p = w.players[pid] else { return }
        var d = 0.0
        if let t = transfer, t != p.transferListed { p.transferListed = t; if t { d -= 7 * sensitivity(p) * (p.personality == .mercenary ? 0.2 : 1) * (0.5 + standing(w, p)) } else { d += 3 } }
        if let l = loan, l != p.loanListed { p.loanListed = l; if l { d -= 3 * sensitivity(p) } }
        p.morale = clamp(p.morale + d, 5, 100)
        w.players[pid] = p
        if standing(w, p) > 0.7 && d < 0 { w.clubs[w.userClubId]!.board.fanMood = clamp(w.club(w.userClubId).board.fanMood - 0.8, 0, 100) }
    }

    /// Selling or releasing someone the squad and fans care about.
    static func departure(_ w: inout World, player p: Player, club: Int, sold: Bool) {
        guard club == w.userClubId else { return }
        let st = standing(w, p)
        let tenure = Double(max(0, w.date - p.joinedClub)) / 365
        let d = -(st * st * 5 + min(tenure, 6) * 0.3) * (sold ? 0.8 : 1.2)
        teamMorale(&w, club: club, d, exceptPlayer: p.id)
        let fans = -(st * 2.2 + min(tenure, 8) * 0.15) * (sold ? 0.6 : 1.0)
        w.clubs[club]!.board.fanMood = clamp(w.club(club).board.fanMood + fans, 0, 100)
        if st > 0.7 { w.clubs[club]!.board.confidence = clamp(w.club(club).board.confidence + (sold && p.value > 5_000_000 ? 0.5 : -0.4), 0, 100) }
        if abs(d) >= 2 { note(&w, "Reaction to \(p.name) leaving", "The dressing room and supporters have reacted to \(p.name)'s departure (squad morale \(Int(d)), fan mood \(String(format: "%.1f", fans))).") }
    }

    /// Changing shape or style costs familiarity; the bigger the change, the bigger the cost.
    static func tacticsChanged(_ w: inout World, old: Tactics, new: Tactics) {
        var cost = 0.0
        if old.formation != new.formation {
            let a = old.slots.map { $0.pos }, b = new.slots.map { $0.pos }
            let diff = zip(a, b).filter { $0.0 != $0.1 }.count
            cost += 1.5 + Double(diff) * 0.7
        }
        cost += Double(abs(old.mentality.rawValue - new.mentality.rawValue)) * 0.8
        cost += Double(abs(old.pressing - new.pressing) + abs(old.defensiveLine - new.defensiveLine) + abs(old.tempo - new.tempo) + abs(old.width - new.width)) * 0.45
        for (x, y) in [(old.counterAttack, new.counterAttack), (old.possessionPlay, new.possessionPlay), (old.directFootball, new.directFootball), (old.highPress, new.highPress), (old.lowBlock, new.lowBlock)] where x != y { cost += 1.0 }
        if old.passing != new.passing { cost += 1.2 }
        guard cost > 0 else { return }
        let uid = w.userClubId
        let relief = 1 - Double(w.bestStaff(uid, .assistant)) * 0.02     // a good assistant smooths changes
        w.clubs[uid]!.chemistry = clamp(w.club(uid).chemistry - cost * relief, 15, 100)
    }

    /// Ticket price: demand falls as price rises above what the market bears for this club.
    static func referencePrice(_ c: Club) -> Double { 12 + Double(c.reputation) * 0.38 }
    static func priceDemandFactor(_ c: Club) -> Double { clamp(pow(referencePrice(c) / Double(max(c.ticketPrice, 1)), 0.75), 0.4, 1.35) }
    static func monthlyFanPriceEffect(_ w: inout World) {
        let uid = w.userClubId; let c = w.club(uid)
        let gap = Double(c.ticketPrice) / referencePrice(c) - 1
        if abs(gap) > 0.12 { w.clubs[uid]!.board.fanMood = clamp(c.board.fanMood - gap * 3, 0, 100); w.clubs[uid]!.fanSatisfaction = clamp(c.fanSatisfaction - gap * 3, 5, 100) }
    }

    /// Press conference reactions scale with the result margin.
    static func press(_ w: inout World, choice: PressChoice, margin: Int, won: Bool, lost: Bool) {
        let uid = w.userClubId
        let k = 1 + Double(min(abs(margin), 4)) * 0.25
        var morale = 0.0, board = 0.0, fans = 0.0
        switch choice {
        case .praise: morale = lost ? -1.5 * k : 3 * k; fans = won ? 1.0 * k : 0
        case .criticise: morale = (lost ? -3 : -2) * k; board = lost ? 0.6 * k : -0.4; fans = lost ? 0.3 : -0.3
        case .opposition: morale = 0.5; board = 0.3; fans = lost ? 0.5 : 0
        case .blame: morale = 2 * k; board = -0.3 * k; fans = 0.4
        }
        teamMorale(&w, club: uid, morale)
        w.clubs[uid]!.board.confidence = clamp(w.club(uid).board.confidence + board, 0, 100)
        w.clubs[uid]!.board.fanMood = clamp(w.club(uid).board.fanMood + fans, 0, 100)
    }
}
