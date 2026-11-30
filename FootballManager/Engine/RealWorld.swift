import Foundation

/// Real clubs and players (sourced from Wikidata, 2026): Premier League + EFL Championship.
/// Real: clubs, stadiums, capacities, founding years, players' names, birth dates, nationalities, positions, photos (Wikimedia Commons).
/// Not real (no free source exists): attribute values/ratings (estimated), staff, sponsors, board owners, and academy filler players
/// added where Wikidata has an incomplete squad.
struct RWClub: Codable { var qid: String; var name: String; var league: Int; var stadium: String; var cap: Int; var founded: Int; var city: String; var logo: String }
struct RWPlayer: Codable { var id: String; var name: String; var dob: String; var pos: String; var alt: [String]; var nat: String; var img: String; var club: String; var ovr: Int; var pot: Int; var est: Bool }
struct RWData: Codable { var clubs: [RWClub]; var players: [RWPlayer] }

enum RealWorld {
    static func load() -> RWData? {
        guard let u = Bundle.main.url(forResource: "real_world", withExtension: "json"), let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(RWData.self, from: d)
    }

    static let colors: [(String, Int, Int, String)] = [
        ("Arsenal", 0xEF0107, 0xFFFFFF, "ARS"), ("Aston Villa", 0x670E36, 0x95BFE5, "AVL"), ("Bournemouth", 0xDA291C, 0x000000, "BOU"), ("Brentford", 0xE30613, 0xFFFFFF, "BRE"),
        ("Brighton", 0x0057B8, 0xFFFFFF, "BHA"), ("Burnley", 0x6C1D45, 0x99D6EA, "BUR"), ("Chelsea", 0x034694, 0xFFFFFF, "CHE"), ("Crystal Palace", 0x1B458F, 0xC4122E, "CRY"),
        ("Everton", 0x003399, 0xFFFFFF, "EVE"), ("Fulham", 0xFFFFFF, 0x000000, "FUL"), ("Leeds", 0xFFFFFF, 0x1D428A, "LEE"), ("Liverpool", 0xC8102E, 0xFFFFFF, "LIV"),
        ("Manchester City", 0x6CABDD, 0xFFFFFF, "MCI"), ("Manchester United", 0xDA291C, 0xFBE122, "MUN"), ("Newcastle", 0x241F20, 0xFFFFFF, "NEW"), ("Nottingham", 0xDD0000, 0xFFFFFF, "NFO"),
        ("Sunderland", 0xEB172B, 0xFFFFFF, "SUN"), ("Tottenham", 0xFFFFFF, 0x132257, "TOT"), ("West Ham", 0x7A263A, 0x1BB1E7, "WHU"), ("Wolverhampton", 0xFDB913, 0x231F20, "WOL"),
        ("Birmingham", 0x0000FF, 0xFFFFFF, "BIR"), ("Blackburn", 0x009EE0, 0xFFFFFF, "BLB"), ("Bolton", 0xFFFFFF, 0x00205B, "BOL"), ("Bristol City", 0xE21A22, 0xFFFFFF, "BRC"),
        ("Cardiff", 0x0070B5, 0xFFFFFF, "CAR"), ("Charlton", 0xD4021D, 0xFFFFFF, "CHA"), ("Coventry", 0x59CBE8, 0xFFFFFF, "COV"), ("Derby", 0xFFFFFF, 0x000000, "DER"),
        ("Hull", 0xF5A81C, 0x000000, "HUL"), ("Ipswich", 0x0044AA, 0xFFFFFF, "IPS"), ("Lincoln", 0xE2231A, 0xFFFFFF, "LIN"), ("Middlesbrough", 0xE21A22, 0xFFFFFF, "MID"),
        ("Millwall", 0x001E62, 0xFFFFFF, "MIL"), ("Norwich", 0xFFF200, 0x00A650, "NOR"), ("Portsmouth", 0x001489, 0xFFFFFF, "POR"), ("Preston", 0xFFFFFF, 0x00205B, "PNE"),
        ("Queens Park", 0x005CAB, 0xFFFFFF, "QPR"), ("Sheffield United", 0xEE2737, 0xFFFFFF, "SHU"), ("Southampton", 0xD71920, 0xFFFFFF, "SOU"), ("Stoke", 0xE03A3E, 0xFFFFFF, "STK"),
        ("Swansea", 0xFFFFFF, 0x000000, "SWA"), ("Watford", 0xFBEE23, 0xED2127, "WAT"), ("West Bromwich", 0x122F67, 0xFFFFFF, "WBA"), ("Wrexham", 0xD71920, 0xFFFFFF, "WRE")
    ]

    static func newWorld(careerName: String, managerName: String, difficulty: Difficulty, seed: UInt64) -> World? {
        guard let data = load() else { return nil }
        let startSeason = 2026   // season 2026/27, data snapshot taken 30 Nov 2026
        let rng = SeededRNG(seed: seed)
        // order clubs by estimated strength within their league
        func strength(_ c: RWClub) -> Double {
            let top = data.players.filter { $0.club == c.qid }.map { $0.ovr }.sorted(by: >).prefix(14)
            return top.isEmpty ? 50 : Double(top.reduce(0, +)) / Double(top.count)
        }
        let d1 = data.clubs.filter { $0.league == 1 }.sorted { strength($0) > strength($1) }
        let d2 = data.clubs.filter { $0.league == 2 }.sorted { strength($0) > strength($1) }
        var w = World(careerId: UUID().uuidString, careerName: careerName, managerName: managerName, season: startSeason, startSeason: startSeason,
                      date: GameDate(2026, 11, 30), userClubId: -1, clubsPerDivision: d1.count, difficulty: difficulty,
                      clubs: IDMap<Club>(), players: IDMap<Player>(), staff: IDMap<Staff>(), rng: rng)
        w.realMode = true
        var idOf: [String: Int] = [:]
        let ordered = d1 + d2
        for (i, c) in ordered.enumerated() {
            idOf[c.qid] = i
            let str = strength(c)
            let rep = clamp(Int((str - 58) * 2.4 + 28), 22, 97)
            let meta = colors.first { c.name.contains($0.0) } ?? ("", WorldData.palette[i % WorldData.palette.count].0, WorldData.palette[i % WorldData.palette.count].1, String(c.name.prefix(3)).uppercased())
            let capacity = c.cap > 1000 ? c.cap : 6000 + (rep - 28) * 700
            let fill = clamp(0.62 + Double(rep) * 0.0034 + w.rng.range(-0.03, 0.03), 0.55, 0.97)
            let att = Int(Double(capacity) * fill)
            let style = [AIStyle.balanced, .balanced, .youthDeveloper, .bigSpender, .stable, .dealer][w.rng.int(0...5)]
            let formation = [FormationKind.f433, .f442, .f4231, .f352, .f4141][w.rng.int(0...4)]
            let ps: PlayStyle = style == .youthDeveloper ? .possession : (style == .stable ? .counter : (style == .bigSpender ? .highPress : PlayStyle.allCases[w.rng.int(0...5)]))
            func lvl() -> Int { clamp(Int((Double(rep) / 6.2 + w.rng.gauss(0, 1.5)).rounded()), 2, 18) }
            let board = Board(confidence: 65, ownerName: w.rng.pick(WorldData.owners), ownerWealth: clamp(rep + w.rng.int(-15...15), 5, 99), ambition: clamp(rep + w.rng.int(-25...25), 10, 99), patience: w.rng.int(30...80), fanMood: 65)
            let mgr = ManagerProfile(name: WorldGenerator.nameOf(&w.rng), ability: clamp(Int(Double(rep) / 7.0 + w.rng.gauss(2, 2)), 4, 19), reputation: rep, preferredFormation: formation, preferredStyle: ps.rawValue, since: w.date)
            var club = Club(id: i, name: c.name, shortName: meta.3, city: c.city.isEmpty ? c.name : c.city, founded: c.founded > 0 ? c.founded : 1900, stadiumName: c.stadium.isEmpty ? c.name + " Ground" : c.stadium,
                            capacity: capacity, colorA: meta.1, colorB: meta.2, crestStyle: i % 6, division: c.league, reputation: rep, fanbase: Int(5000 * exp(0.075 * Double(rep))),
                            avgAttendance: att, ticketPrice: Int(12 + Double(rep) * 0.38), seasonTicketHolders: Int(Double(att) * 0.55), trainingLevel: lvl(), youthLevel: lvl(), medicalLevel: lvl(), scoutingLevel: lvl(), commercialLevel: lvl(),
                            balance: 0, transferBudget: 0, wageBudget: 0, debt: 0, style: style, identity: "\(c.name) – \(c.stadium.isEmpty ? "" : "home of \(c.stadium); ")" + (c.founded > 0 ? "founded \(c.founded)." : ""),
                            tactics: Tactics.preset(formation, ps), manager: mgr, board: board)
            club.lastSeasonPosition = c.league == 1 ? i + 1 : i - d1.count + 1
            w.clubs[i] = club
            w.books[i] = FinanceBook()
        }
        for p in data.players { w.usedNames.insert(p.name) }
        for c in ordered {
            let cid = idOf[c.qid]!
            let base = strength(c)
            var made: [Player] = []
            for rp in data.players where rp.club == c.qid {
                guard let pos = Position(rawValue: rp.pos) else { continue }
                let y = Int(rp.dob.prefix(4)) ?? 1998, m = Int(rp.dob.dropFirst(5).prefix(2)) ?? 6, dd = Int(rp.dob.suffix(2)) ?? 15
                let parts = rp.name.split(separator: " ", maxSplits: 1).map(String.init)
                let age = startSeason - y
                var p = Player(id: w.newPlayerId(), first: parts.count > 1 ? parts[0] : "", last: parts.count > 1 ? parts[1] : rp.name, nationality: rp.nat, dob: GameDate(y, m, dd), position: pos,
                               altPositions: rp.alt.compactMap { Position(rawValue: $0) }, foot: w.rng.pick([Foot.right, .right, .right, .left, .both]), attrs: Attributes(),
                               overall: rp.ovr, potential: rp.pot, value: 0, wage: 0, contractEnd: startSeason + 1 + w.rng.int(0...3), personality: w.rng.pick(Personality.allCases), clubId: cid)
                p.attrs = PlayerFactory.makeAttributes(pos: pos, target: rp.ovr, age: age, rng: &w.rng)
                p.recalc(); p.potential = max(rp.pot, p.overall)
                p.look = PlayerFactory.randomLook(nat: rp.nat, rng: &w.rng); p.look.real = true; p.isReal = true
                p.injuryProne = w.rng.int(3...16); p.growth = w.rng.range(0.6, 1.4); p.joinedClub = w.date
                p.morale = w.rng.range(60, 85); p.sharpness = w.rng.range(55, 80)
                p.level = (age <= 18 && Double(p.overall) < base - 9) ? .youth : .first
                p.role = .rotation
                p.wage = Economy.wage(overall: p.overall, age: age, role: .firstTeam, personality: p.personality, rng: &w.rng)
                p.value = Economy.marketValue(p, season: startSeason, date: w.date)
                made.append(p)
            }
            // fill gaps with clearly-labelled generated academy players (Wikidata squads are incomplete)
            func addAcademy(_ pos: Position, level: SquadLevel) {
                var p = PlayerFactory.make(world: &w, position: pos, target: clamp(Int(base) - 11, 34, 70), age: w.rng.int(17...20), clubId: cid, level: level, boost: 6)
                p.isReal = false; p.role = level == .youth ? .prospect : .backup
                w.players[p.id] = p
                made.append(p)
            }
            while made.filter({ $0.position == .GK }).count < 3 { addAcademy(.GK, level: .reserve) }
            var cycle = 0
            let fill: [Position] = [.CB, .RB, .LB, .CM, .ST, .CB, .CM, .RW, .LW, .CDM]
            while made.filter({ $0.level != .youth }).count < 24 { addAcademy(fill[cycle % fill.count], level: .reserve); cycle += 1 }
            let have = made.filter { $0.level == .youth }.count
            for k in 0..<max(0, 4 - have) { addAcademy(fill[(k * 3) % fill.count], level: .youth) }
            let top = made.filter { $0.level != .youth }.sorted { $0.overall > $1.overall }
            for (i, var p) in made.enumerated() {
                if let r = top.firstIndex(where: { $0.id == p.id }) { p.role = r < 4 ? .keyPlayer : (r < 14 ? .firstTeam : .rotation) }
                if p.level == .youth { p.role = .prospect; p.contractEnd = startSeason + 2 }
                w.players[p.id] = p; _ = i
            }
            PlayerFactory.assignShirtNumbers(world: &w, clubId: cid)
            let q = 4.0 + Double(w.club(cid).reputation) / 7.0
            for role in StaffRole.allCases { for _ in 0..<role.standardCount { _ = PlayerFactory.makeStaff(world: &w, role: role, clubId: cid, quality: q) } }
        }
        for _ in 0..<30 { _ = PlayerFactory.makeStaff(world: &w, role: w.rng.pick(StaffRole.allCases), clubId: -1, quality: w.rng.range(5, 15)) }
        for c in w.clubs.all {
            var club = c
            let wageWeekly = w.wageBill(c.id) + w.staffWageBill(c.id)
            let annual = wageWeekly * 52
            club.wageBudget = Int(Double(wageWeekly) * 1.12)
            club.balance = Int(Double(annual) * w.rng.range(0.08, 0.5))
            club.transferBudget = Int(Double(annual) * w.rng.range(0.10, 0.28))
            club.seasonStartBalance = club.balance
            w.clubs[c.id] = club
        }
        SponsorEngine.seedAllDeals(&w)
        for c in w.clubs.all { AIManager.autoPickLineup(&w, clubId: c.id) }
        SeasonEngine.scheduleSeason(&w)
        return w
    }
}
