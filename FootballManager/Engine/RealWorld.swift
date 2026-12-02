import Foundation

/// Real clubs and players: top two divisions of England, Spain, Germany, Italy and France (2026-27 membership and squads).
/// Real (Transfermarkt, ESPN, Wikidata/Wikipedia): clubs, stadiums, players' names, birth dates, nationalities, positions, market values, photos,
/// head coaches, backroom staff names and owners/presidents.
/// Estimated: attribute values/ratings (derived from market value, age and known star ratings). Generated: sponsors, missing staff roles, and academy filler players.
struct RWCoach: Codable { var name: String; var dob: String?; var nat: String? }
struct RWClub: Codable { var qid: String; var name: String; var league: Int; var stadium: String; var cap: Int; var founded: Int; var city: String; var logo: String; var country: String?; var coach: RWCoach?; var wiki: String?; var tm: String?; var owner: String?; var staff: [RWStaff]?; var ca: Int?; var cb: Int? }
struct RWStaff: Codable { var name: String; var role: String; var age: Int; var nat: String }
struct RWPlayer: Codable { var id: String; var name: String; var dob: String; var pos: String; var alt: [String]; var nat: String; var img: String; var club: String; var ovr: Int; var pot: Int; var est: Bool; var val: Int?; var num: Int? }
struct RWData: Codable { var clubs: [RWClub]; var players: [RWPlayer] }

enum RealWorld {
    static func load() -> RWData? {
        guard let u = Bundle.main.url(forResource: "real_world", withExtension: "json"), let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(RWData.self, from: d)
    }

    /// Saves from 0.0.17 and earlier let made-up sponsors rename every ground. Put the real names back.
    static func repairGrounds(_ w: inout World) {
        guard w.realMode, let data = load() else { return }
        var real: [String: String] = [:]
        for c in data.clubs where !c.stadium.isEmpty { real[c.name + "|" + (c.country ?? "")] = c.stadium; real[c.name] = real[c.name] ?? c.stadium }
        for c in w.clubs.all where c.homeGround == nil {
            if let name = real[c.name + "|" + (c.country ?? "")] ?? real[c.name], name != c.stadiumName { w.clubs[c.id]!.stadiumName = name }
        }
    }

    static var countries: [String] { ["England", "Spain", "Germany", "Italy", "France", "Netherlands", "Portugal", "Scotland", "Belgium", "Turkey"] }
    static func leagueName(_ country: String, _ tier: Int) -> String {
        switch (country, tier) {
        case ("England", 1): return "Premier League"; case ("England", _): return "EFL Championship"
        case ("Spain", 1): return "La Liga"; case ("Spain", _): return "Segunda División"
        case ("Germany", 1): return "Bundesliga"; case ("Germany", _): return "2. Bundesliga"
        case ("Italy", 1): return "Serie A"; case ("Italy", _): return "Serie B"
        case ("France", 1): return "Ligue 1"; case ("France", _): return "Ligue 2"
        case ("Netherlands", 1): return "Eredivisie"; case ("Netherlands", _): return "Eerste Divisie"
        case ("Portugal", 1): return "Primeira Liga"; case ("Portugal", _): return "Liga Portugal 2"
        case ("Scotland", 1): return "Scottish Premiership"; case ("Scotland", _): return "Scottish Championship"
        case ("Belgium", 1): return "Belgian Pro League"; case ("Belgium", _): return "Challenger Pro League"
        case ("Turkey", 1): return "Süper Lig"; default: return "TFF 1. Lig"
        }
    }

    static func newWorld(careerName: String, managerName: String, difficulty: Difficulty, seed: UInt64, country: String = "England") -> World? {
        guard let data = load() else { return nil }
        let startSeason = 2026   // season 2026/27; squads as of 1 June 2026
        let rng = SeededRNG(seed: seed)
        // order clubs by estimated strength within their league
        var byClub: [String: [Int]] = [:]
        for p in data.players { byClub[p.club, default: []].append(p.ovr) }
        var strengthCache: [String: Double] = [:]
        for (q, v) in byClub { let top = v.sorted(by: >).prefix(14); strengthCache[q] = Double(top.reduce(0, +)) / Double(max(1, top.count)) }
        func strength(_ c: RWClub) -> Double { strengthCache[c.qid] ?? 50 }
        func home(_ c: RWClub) -> Bool { (c.country ?? "England") == country }
        let d1 = data.clubs.filter { $0.league == 1 && home($0) }.sorted { strength($0) > strength($1) }
        let d2 = data.clubs.filter { $0.league == 2 && home($0) }.sorted { strength($0) > strength($1) }
        let abroad = data.clubs.filter { !home($0) }.sorted { strength($0) > strength($1) }
        var w = World(careerId: UUID().uuidString, careerName: careerName, managerName: managerName, season: startSeason, startSeason: startSeason,
                      date: GameDate(2026, 6, 1), userClubId: -1, clubsPerDivision: d1.count, difficulty: difficulty,
                      clubs: IDMap<Club>(), players: IDMap<Player>(), staff: IDMap<Staff>(), rng: rng)
        w.realMode = true; w.homeCountry = country
        var idOf: [String: Int] = [:]
        let ordered = d1 + d2 + abroad
        for (i, c) in ordered.enumerated() {
            idOf[c.qid] = i
            let str = strength(c)
            let abr = !home(c)
            let rep = clamp(Int((str - 58) * 2.4 + 28) - (abr && c.league == 2 ? 4 : 0), 22, 97)
            var meta = RealWorld.meta(for: c.name, index: i)
            if !RealWorld.hasKnownColors(c.name), let ca = c.ca, let cb = c.cb { meta.a = ca; meta.b = cb }
            let capacity = c.cap > 1000 ? c.cap : 6000 + (rep - 28) * 700
            let fill = clamp(0.62 + Double(rep) * 0.0034 + w.rng.range(-0.03, 0.03), 0.55, 0.97)
            let att = Int(Double(capacity) * fill)
            let style = [AIStyle.balanced, .balanced, .youthDeveloper, .bigSpender, .stable, .dealer][w.rng.int(0...5)]
            var formation = [FormationKind.f433, .f442, .f4231, .f352, .f4141][w.rng.int(0...4)]
            var ps: PlayStyle = style == .youthDeveloper ? .possession : (style == .stable ? .counter : (style == .bigSpender ? .highPress : PlayStyle.allCases[w.rng.int(0...5)]))
            if let sig = SignatureStyles.lookup(c.name) { formation = sig.0; ps = sig.1 }   // well-known identities (e.g. Atlético low block, Liverpool press)
            func lvl() -> Int { clamp(Int((Double(rep) / 6.2 + w.rng.gauss(0, 1.5)).rounded()), 2, 18) }
            let board = Board(confidence: 65, ownerName: (c.owner ?? "").isEmpty ? w.rng.pick(WorldData.owners) : c.owner!, ownerWealth: clamp(rep + w.rng.int(-15...15), 5, 99), ambition: clamp(rep + w.rng.int(-25...25), 10, 99), patience: w.rng.int(30...80), fanMood: 65)
            let mgr = ManagerProfile(name: c.coach?.name ?? WorldGenerator.nameOf(&w.rng), ability: clamp(Int(Double(rep) / 7.0 + w.rng.gauss(2, 2)), 4, 19), reputation: rep, preferredFormation: formation, preferredStyle: ps.rawValue, since: w.date)
            var club = Club(id: i, name: c.name, shortName: meta.code, city: c.city.isEmpty ? c.name : c.city, founded: c.founded > 0 ? c.founded : 1900, stadiumName: c.stadium.isEmpty ? c.name + " Ground" : c.stadium,
                            capacity: capacity, colorA: meta.a, colorB: meta.b, crestStyle: i % 6, division: abr ? 3 : c.league, reputation: rep, fanbase: Int(5000 * exp(0.075 * Double(rep))),
                            avgAttendance: att, ticketPrice: Int(12 + Double(rep) * 0.38), seasonTicketHolders: Int(Double(att) * 0.55), trainingLevel: lvl(), youthLevel: lvl(), medicalLevel: lvl(), scoutingLevel: lvl(), commercialLevel: lvl(),
                            balance: 0, transferBudget: 0, wageBudget: 0, debt: 0, style: style, identity: "\(c.name) – \(c.stadium.isEmpty ? "" : "home of \(c.stadium); ")" + (c.founded > 0 ? "founded \(c.founded)." : ""),
                            tactics: Tactics.preset(formation, ps), manager: mgr, board: board)
            club.board.ownerReal = !(c.owner ?? "").isEmpty
            club.country = c.country ?? "England"
            club.lastSeasonPosition = abr ? 0 : (c.league == 1 ? i + 1 : i - d1.count + 1)
            w.clubs[i] = club
            w.books[i] = FinanceBook()
        }
        // real rivalries
        for (a, b) in Rivalries.pairs {
            var found: (RWClub, RWClub)?
            outer: for ca in ordered where Rivalries.matches(ca.name, a) { for cb in ordered where cb.qid != ca.qid && cb.country == ca.country && Rivalries.matches(cb.name, b) { found = (ca, cb); break outer } }
            guard let (ca, cb) = found, let ia = idOf[ca.qid], let ib = idOf[cb.qid], ia != ib else { continue }
            if !w.clubs[ia]!.rivals.contains(ib) { w.clubs[ia]!.rivals.append(ib) }
            if !w.clubs[ib]!.rivals.contains(ia) { w.clubs[ib]!.rivals.append(ia) }
        }
        for c in w.clubs.all where !c.rivals.isEmpty { w.clubs[c.id]!.identity += " Derby rivals: " + c.rivals.map { w.clubs[$0]!.name }.joined(separator: ", ") + "." }
        for p in data.players { w.usedNames.insert(p.name) }
        for c in ordered {
            let cid = idOf[c.qid]!
            let base = strength(c)
            var made: [Player] = []
            for rp in data.players where rp.club == c.qid {  // squads as of 1 June 2026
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
            let minGK = home(c) ? 3 : 2, minSquad = home(c) ? 24 : 20
            while made.filter({ $0.position == .GK }).count < minGK { addAcademy(.GK, level: .reserve) }
            var cycle = 0
            let fill: [Position] = [.CB, .RB, .LB, .CM, .ST, .CB, .CM, .RW, .LW, .CDM]
            while made.filter({ $0.level != .youth }).count < minSquad { addAcademy(fill[cycle % fill.count], level: .reserve); cycle += 1 }
            let have = made.filter { $0.level == .youth }.count
            if home(c) { for k in 0..<max(0, 4 - have) { addAcademy(fill[(k * 3) % fill.count], level: .youth) } }
            let top = made.filter { $0.level != .youth }.sorted { $0.overall > $1.overall }
            for (i, var p) in made.enumerated() {
                if let r = top.firstIndex(where: { $0.id == p.id }) { p.role = r < 4 ? .keyPlayer : (r < 14 ? .firstTeam : .rotation) }
                if p.level == .youth { p.role = .prospect; p.contractEnd = startSeason + 2 }
                w.players[p.id] = p; _ = i
            }
            PlayerFactory.assignShirtNumbers(world: &w, clubId: cid)
            let q = 4.0 + Double(w.club(cid).reputation) / 7.0
            if home(c) {
                for role in StaffRole.allCases {
                    let real = (c.staff ?? []).filter { StaffRole(rawValue: $0.role) == role }
                    for k in 0..<role.standardCount {
                        var s = PlayerFactory.makeStaff(world: &w, role: role, clubId: cid, quality: q)
                        if k < real.count {   // real name, age and nationality from Transfermarkt
                            let parts = real[k].name.split(separator: " ", maxSplits: 1).map(String.init)
                            s.first = parts.count > 1 ? parts[0] : ""; s.last = parts.count > 1 ? parts[1] : real[k].name
                            if real[k].age > 0 { s.age = real[k].age; s.experience = max(0, real[k].age - 28) }
                            if !real[k].nat.isEmpty { s.nationality = real[k].nat }
                            s.real = true; w.staff[s.id] = s
                        }
                    }
                }
            }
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
