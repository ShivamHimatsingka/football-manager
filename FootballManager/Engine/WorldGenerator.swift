import Foundation

enum WorldGenerator {
    /// Builds a complete fictional football world. The user's club is chosen afterwards via `startCareer`.
    static func newWorld(careerName: String, managerName: String, startSeason: Int, clubsPerDivision: Int, difficulty: Difficulty, seed: UInt64) -> World {
        var rng = SeededRNG(seed: seed)
        let n = clamp(clubsPerDivision, 4, 20) & ~1   // even
        let seeds = Array(WorldData.clubs.prefix(n * 2))
        var w = World(careerId: UUID().uuidString, careerName: careerName, managerName: managerName,
                      season: startSeason, startSeason: startSeason, date: GameDate(startSeason, 7, 1), userClubId: -1,
                      clubsPerDivision: n, difficulty: difficulty, clubs: IDMap<Club>(), players: IDMap<Player>(), staff: IDMap<Staff>(), rng: rng)
        rng = w.rng
        let total = seeds.count
        for (i, s) in seeds.enumerated() {
            let repBase = 90.0 - Double(i) * (62.0 / Double(max(total - 1, 1)))
            let rep = clamp(Int((repBase + rng.gauss(0, 2.2)).rounded()), 20, 97)
            let pal = WorldData.palette[(i * 7 + 3) % WorldData.palette.count]
            let capBase = 6000 + Double(rep - 28) * 760
            let capacity = clamp(Int(capBase * rng.range(0.88, 1.12) / 500) * 500, 4000, 70000)
            let fill = clamp(0.52 + Double(rep) * 0.0042 + rng.range(-0.04, 0.04), 0.5, 0.96)
            let att = Int(Double(capacity) * fill)
            let style = [AIStyle.balanced, .balanced, .youthDeveloper, .bigSpender, .stable, .dealer][rng.int(0...5)]
            let formation = [FormationKind.f433, .f442, .f4231, .f352, .f4141, .f451, .f343][rng.int(0...6)]
            let playStyle: PlayStyle = style == .youthDeveloper ? .possession : (style == .stable ? .counter : (style == .bigSpender ? .highPress : PlayStyle.allCases[rng.int(0...5)]))
            func lvl(_ off: Double = 0) -> Int { clamp(Int((Double(rep) / 6.2 + off + rng.gauss(0, 1.5)).rounded()), 2, 18) }
            let division = i < n ? 1 : 2
            let owner = rng.pick(WorldData.owners)
            let board = Board(confidence: 65, ownerName: owner, ownerWealth: clamp(rep + rng.int(-15...15), 5, 99), ambition: clamp(rep + rng.int(-25...25), 10, 99), patience: rng.int(30...80), fanMood: 65)
            let mgr = ManagerProfile(name: nameOf(&rng), ability: clamp(Int(Double(rep) / 7.0 + rng.gauss(2, 2)), 4, 19), reputation: clamp(rep + rng.int(-10...10), 5, 99),
                                     preferredFormation: formation, preferredStyle: playStyle.rawValue, since: w.date)
            var club = Club(id: i, name: s.name, shortName: s.short, city: s.city, founded: rng.int(1868...1932), stadiumName: s.stadium, capacity: capacity,
                            colorA: pal.0, colorB: pal.1, crestStyle: i % 6, division: division, reputation: rep, fanbase: Int(5000 * exp(0.075 * Double(rep))),
                            avgAttendance: att, ticketPrice: Int(12 + Double(rep) * 0.38), seasonTicketHolders: Int(Double(att) * 0.55),
                            trainingLevel: lvl(), youthLevel: lvl(), medicalLevel: lvl(), scoutingLevel: lvl(-1), commercialLevel: lvl(0.5),
                            balance: 0, transferBudget: 0, wageBudget: 0, debt: 0, style: style, identity: rng.pick(WorldData.identities),
                            tactics: Tactics.preset(formation, playStyle), manager: mgr, board: board)
            club.titles = max(0, Int(Double(rep - 45) / 6.0 + rng.gauss(0, 2)))
            club.lastSeasonPosition = division == 1 ? i + 1 : i - n + 1
            w.clubs[i] = club
            w.books[i] = FinanceBook()
        }
        w.rng = rng
        for i in 0..<total {
            var rngLocal = w.rng
            let rep = w.clubs[i]!.reputation
            w.rng = rngLocal
            let base = 52.0 + Double(rep - 28) * 0.40
            PlayerFactory.populate(world: &w, clubId: i, baseOverall: base)
            // staff
            let q = 4.0 + Double(rep) / 7.0
            for role in StaffRole.allCases {
                for _ in 0..<role.standardCount { _ = PlayerFactory.makeStaff(world: &w, role: role, clubId: i, quality: q) }
            }
            rngLocal = w.rng
            _ = rngLocal
        }
        RealPlayers.inject(&w)
        // free agents
        for _ in 0..<70 {
            let pos = w.rng.pick(PlayerFactory.squadTemplate)
            let age = PlayerFactory.randomAge(&w.rng)
            let target = clamp(Int(w.rng.gauss(54, 7)), 38, 72)
            var p = PlayerFactory.make(world: &w, position: pos, target: target, age: age, clubId: -1, level: .first)
            p.wage = Economy.demandedWage(p, club: nil, date: w.date)
            p.role = .rotation
            w.players[p.id] = p
        }
        for _ in 0..<30 {
            let role = w.rng.pick(StaffRole.allCases)
            _ = PlayerFactory.makeStaff(world: &w, role: role, clubId: -1, quality: w.rng.range(5, 15))
        }
        // finances, lineups, sponsors
        for c in w.clubs.all {
            var club = c
            let wageWeekly = w.wageBill(c.id) + w.staffWageBill(c.id)
            let annual = wageWeekly * 52
            club.wageBudget = Int(Double(wageWeekly) * 1.12)
            club.balance = Int(Double(annual) * w.rng.range(0.08, 0.5))
            club.transferBudget = Int(Double(annual) * w.rng.range(0.10, 0.28))
            if w.rng.chance(club.style == .stable ? 0.1 : 0.4) { club.debt = Int(Double(annual) * w.rng.range(0.1, 0.5)) }
            club.seasonStartBalance = club.balance
            w.clubs[c.id] = club
        }
        SponsorEngine.seedAllDeals(&w)
        for c in w.clubs.all { AIManager.autoPickLineup(&w, clubId: c.id) }
        SeasonEngine.scheduleSeason(&w)
        w.records = Records()
        return w
    }

    static func nameOf(_ rng: inout SeededRNG) -> String {
        let nat = PlayerFactory.pickNationality(&rng)
        let (f, l) = PlayerFactory.randomName(nat, &rng)
        return f + " " + l
    }

    /// Assign the user to a club and create the first board objectives and welcome mail.
    static func startCareer(_ w: inout World, clubId: Int) {
        w.userClubId = clubId
        w.clubs[clubId]?.autoPick = false
        let fm = w.clubs[clubId]!.tactics.formation
        w.clubs[clubId]?.manager = ManagerProfile(name: w.managerName, ability: 10, reputation: 40, preferredFormation: fm, preferredStyle: "Balanced", since: w.date)
        BoardEngine.setObjectives(&w, clubId: clubId)
        let club = w.club(clubId)
        let objText = club.board.objectives.map { "• " + $0.text }.joined(separator: "\n")
        Inbox.send(&w, .board, "\(club.board.ownerName) (Board)", "Welcome to \(club.name)",
                   "Welcome, \(w.managerName). On behalf of the board I'd like to say how pleased we are to have you at \(club.name).\n\nOur objectives for \(Fmt.season(w.season)):\n\(objText)\n\nYour budgets: transfers \(Fmt.money(club.transferBudget)), weekly wages \(Fmt.money(club.wageBudget)). Please keep the club financially healthy.\n\nThe summer transfer window is open — good luck.", urgent: false)
        Inbox.send(&w, .staff, "\(w.bestStaffName(clubId, .assistant)) (Assistant Manager)", "Squad assessment",
                   "Boss, I've reviewed the squad. Have a look at the Squad and Tactics screens, set your starting XI, and check the Training screen before the first friendly. Let me know if you need a hand.", urgent: false)
        News.post(&w, .club, "\(w.managerName) appointed as manager of \(club.name)", "\(club.name) have named \(w.managerName) as their new manager ahead of the \(Fmt.season(w.season)) campaign.", [clubId], importance: 2)
        AIManager.autoPickLineup(&w, clubId: clubId)
        CupEngine.announceQualification(&w)
    }
}

extension World {
    func bestStaffName(_ clubId: Int, _ role: StaffRole) -> String {
        staffOf(clubId, role: role).first?.name ?? "Your assistant"
    }
}
