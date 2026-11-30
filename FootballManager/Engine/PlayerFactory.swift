import Foundation

enum Economy {
    static func baseValue(_ eff: Double) -> Double { 20_000 * pow(1.19, eff - 40) }

    static func ageMult(_ age: Int) -> Double {
        switch age {
        case ..<24: return 1.15
        case 24...28: return 1.0
        case 29: return 0.85
        case 30: return 0.7
        case 31: return 0.55
        case 32: return 0.4
        case 33: return 0.28
        default: return 0.18
        }
    }

    static func marketValue(_ p: Player, season: Int, date: GameDate) -> Int {
        let age = p.age(on: date)
        let youthFactor: Double = age <= 19 ? 0.6 : (age == 20 ? 0.5 : (age == 21 ? 0.4 : (age == 22 ? 0.3 : (age == 23 ? 0.2 : (age == 24 ? 0.1 : 0)))))
        let eff = Double(p.overall) + Double(p.potential - p.overall) * youthFactor
        var v = baseValue(eff) * ageMult(age)
        let yearsLeft = p.contractEnd - (date.month >= 7 ? date.year + 1 : date.year)
        let cm: Double = yearsLeft <= 0 ? 0.5 : (yearsLeft == 1 ? 0.75 : (yearsLeft == 2 ? 0.92 : 1.0))
        v *= cm
        if p.position == .GK { v *= 0.85 }
        if p.position == .ST || p.position == .CAM || p.position == .RW || p.position == .LW { v *= 1.1 }
        // form: strong recent performance lifts value, poor form drops it
        v *= 1 + clamp((p.form - 6.6) * 0.06, -0.12, 0.2)
        // morale-neutral; reputation of nothing else
        return max(5_000, Int(v / 1000) * 1000)
    }

    static func wage(overall: Int, age: Int, role: SquadRole, personality: Personality, rng: inout SeededRNG) -> Int {
        var w = 400 * pow(1.14, Double(overall - 40))
        if age < 20 { w *= 0.5 } else if age < 22 { w *= 0.75 }
        w *= role.wageFactor
        if personality == .mercenary { w *= 1.2 }
        if personality == .loyal { w *= 0.92 }
        w *= rng.range(0.9, 1.1)
        return max(200, Int(w / 50) * 50)
    }

    /// Wage a player would demand from a given club
    static func demandedWage(_ p: Player, club: Club?, date: GameDate) -> Int {
        var w = 400 * pow(1.14, Double(p.overall - 40)) * (0.75 + Double(p.potential - p.overall) * 0.012)
        let age = p.age(on: date)
        if age < 20 { w *= 0.55 } else if age < 22 { w *= 0.8 }
        if age > 31 { w *= 0.9 }
        if p.personality == .mercenary { w *= 1.25 }
        if p.personality == .loyal { w *= 0.9 }
        if let c = club {
            // prestige discount/premium
            let prestige = Double(c.reputation)
            let pull = Double(p.overall) - 45
            if prestige < pull + 15 && p.personality == .ambitious { w *= 1.15 }
            if prestige > 70 { w *= 1.05 }
        }
        return max(200, Int(w / 50) * 50)
    }

    static func releaseCost(_ p: Player, date: GameDate) -> Int {
        let yearsLeft = max(0, p.contractEnd - (date.month >= 7 ? date.year + 1 : date.year)) + 1
        return p.wage * 52 * min(yearsLeft, 3) / 2
    }
}

enum PlayerFactory {
    static func pickNationality(_ rng: inout SeededRNG) -> String {
        WorldData.nationalities[rng.weighted(WorldData.nationalityWeights)]
    }
    static func randomName(_ nat: String, _ rng: inout SeededRNG) -> (String, String) {
        (rng.pick(WorldData.firstNames[nat] ?? WorldData.firstNames["England"]!), rng.pick(WorldData.lastNames[nat] ?? WorldData.lastNames["England"]!))
    }

    static func alternatives(for pos: Position, _ rng: inout SeededRNG) -> [Position] {
        let cands = Position.allCases.filter { $0 != pos && $0 != .GK && pos != .GK && Position.distance($0, pos) < 0.36 }
        if cands.isEmpty || !rng.chance(0.4) { return [] }
        return [rng.pick(cands)]
    }

    static func potential(overall: Int, age: Int, rng: inout SeededRNG, boost: Double = 0) -> Int {
        let g: Double
        switch age {
        case ..<18: g = rng.gauss(14 + boost, 6)
        case 18...19: g = rng.gauss(10 + boost, 5)
        case 20...21: g = rng.gauss(7 + boost, 4)
        case 22...23: g = rng.gauss(4 + boost * 0.5, 3)
        case 24...26: g = rng.gauss(1.5, 1.5)
        default: g = max(0, rng.gauss(0.3, 0.6))
        }
        return clamp(overall + max(Int(g.rounded()), age < 27 ? 1 : 0), overall, 96)
    }

    static func makeAttributes(pos: Position, target: Int, age: Int, rng: inout SeededRNG) -> Attributes {
        var a = Attributes(30)
        let w = Dictionary(uniqueKeysWithValues: pos.weights.map { ($0.0, $0.1) })
        let maxW = w.values.max() ?? 0.2
        let base = Double(target)
        for attr in Attr.allCases {
            let isGKAttr = attr.group == .goalkeeping
            var v: Double
            if pos == .GK {
                if isGKAttr || w[attr] != nil { v = base + rng.gauss(0, 5) }
                else { v = base - 22 + rng.gauss(0, 7) }
                if !isGKAttr { v = min(v, 62) }
            } else if isGKAttr {
                v = rng.range(6, 24)
            } else if let wt = w[attr] {
                v = base + 5 * (wt / maxW) + rng.gauss(0, 6)
            } else {
                v = base - 12 + rng.gauss(0, 8)
            }
            if age > 30 {
                if Attr.physicalSet.contains(attr) { v -= Double(age - 30) * 2.2 }
                if attr == .vision || attr == .decisions || attr == .composure || attr == .positioning { v += Double(age - 30) * 1.5 }
            }
            if age < 20 && Attr.physicalSet.contains(attr) && attr != .pace && attr != .acceleration { v -= Double(20 - age) * 2.0 }
            a[attr] = Int(v.rounded())
        }
        // tune toward the target overall
        for _ in 0..<4 {
            let cur = a.rating(at: pos)
            let diff = Double(target) - cur
            if abs(diff) < 0.6 { break }
            for (attr, _) in pos.weights { a[attr] = a[attr] + Int((diff * 1.1).rounded()) }
        }
        return a
    }

    static func randomLook(nat: String, rng: inout SeededRNG) -> Look {
        let w: [Double]
        switch nat {
        case "Nigeria": w = [0, 0, 0, 0.08, 0.32, 0.6]
        case "Brazil": w = [0.12, 0.25, 0.28, 0.17, 0.1, 0.08]
        case "France": w = [0.33, 0.3, 0.1, 0.07, 0.1, 0.1]
        case "Netherlands", "England": w = [0.45, 0.33, 0.08, 0.04, 0.05, 0.05]
        case "Spain", "Italy", "Portugal", "Argentina", "Croatia": w = [0.3, 0.45, 0.2, 0.04, 0.01, 0]
        default: w = [0.6, 0.32, 0.06, 0.01, 0.01, 0]
        }
        var l = Look()
        l.skin = rng.weighted(w)
        l.hairStyle = rng.weighted([0.06, 0.34, 0.14, 0.14, l.skin >= 4 ? 0.2 : 0.02, 0.1, 0.08, 0.14])
        l.hairColor = l.skin >= 4 ? (rng.chance(0.95) ? 0 : 1) : rng.weighted([0.28, 0.32, 0.2, 0.15, 0.05, 0])
        l.beard = rng.weighted([0.6, 0.25, 0.15])
        return l
    }

    static func randomDOB(age: Int, on date: GameDate, rng: inout SeededRNG) -> GameDate {
        let year = date.year - age - (date.month >= 7 ? 0 : 1)
        return GameDate(year, rng.int(1...12), rng.int(1...28))
    }

    @discardableResult
    static func make(world: inout World, position: Position, target: Int, age: Int, clubId: Int, level: SquadLevel, nationality: String? = nil, boost: Double = 0) -> Player {
        let nat = nationality ?? pickNationality(&world.rng)
        var (f, l) = randomName(nat, &world.rng)
        var tries = 0
        while world.usedNames.contains(f + " " + l) && tries < 40 { (f, l) = randomName(nat, &world.rng); tries += 1 }
        if tries >= 40 { l += " " + String(UnicodeScalar(UInt8(65 + world.rng.int(0...25)))) + "." }
        world.usedNames.insert(f + " " + l)
        let attrs = makeAttributes(pos: position, target: target, age: age, rng: &world.rng)
        let personality = world.rng.pick(Personality.allCases)
        let foot: Foot = {
            let r = world.rng.double()
            if position == .LB || position == .LW || position == .LM { return r < 0.7 ? .left : (r < 0.88 ? .right : .both) }
            if position == .RB || position == .RW || position == .RM { return r < 0.8 ? .right : (r < 0.9 ? .left : .both) }
            return r < 0.7 ? .right : (r < 0.92 ? .left : .both)
        }()
        let id = world.newPlayerId()
        var p = Player(id: id, first: f, last: l, nationality: nat,
                       dob: randomDOB(age: age, on: world.date, rng: &world.rng),
                       position: position, altPositions: alternatives(for: position, &world.rng), foot: foot,
                       attrs: attrs, overall: target, potential: target, value: 0, wage: 0,
                       contractEnd: world.date.year + (world.date.month >= 7 ? 1 : 0) + world.rng.int(0...4),
                       personality: personality, clubId: clubId)
        p.look = randomLook(nat: nat, rng: &world.rng)
        p.recalc()
        p.potential = potential(overall: p.overall, age: age, rng: &world.rng, boost: boost)
        p.level = level
        p.morale = world.rng.range(60, 85)
        p.fitness = 100
        p.sharpness = world.rng.range(55, 80)
        p.injuryProne = world.rng.int(3...16)
        p.growth = world.rng.range(0.6, 1.4)
        p.form = 6.5
        p.joinedClub = world.date
        p.wage = Economy.wage(overall: p.overall, age: age, role: .firstTeam, personality: personality, rng: &world.rng)
        p.value = Economy.marketValue(p, season: world.season, date: world.date)
        return p
    }

    static let squadTemplate: [Position] = [.GK, .GK, .GK, .CB, .CB, .CB, .CB, .CB, .RB, .RB, .LB, .LB, .CDM, .CDM, .CM, .CM, .CM, .CM, .CAM, .CAM, .RM, .LM, .RW, .LW, .LW, .RW, .ST, .ST, .ST, .ST]

    static func randomAge(_ rng: inout SeededRNG) -> Int {
        let r = rng.double()
        if r < 0.14 { return rng.int(17...20) }
        if r < 0.42 { return rng.int(21...24) }
        if r < 0.78 { return rng.int(25...29) }
        if r < 0.94 { return rng.int(30...33) }
        return rng.int(34...36)
    }

    /// Build a club's squad around a target strength.
    static func populate(world: inout World, clubId: Int, baseOverall: Double) {
        var created: [Player] = []
        let starterNeeds: [Position: Int] = [.GK: 1, .CB: 2, .RB: 1, .LB: 1, .CDM: 1, .CM: 2, .CAM: 1, .RM: 1, .LM: 1, .RW: 1, .LW: 1, .ST: 2]
        var seen: [Position: Int] = [:]
        for (i, pos) in squadTemplate.enumerated() {
            var age = randomAge(&world.rng)
            if pos == .GK && age < 20 { age += 4 }
            seen[pos, default: 0] += 1
            let isStarter = seen[pos]! <= (starterNeeds[pos] ?? 1)
            let bonus = isStarter ? 3.0 : -4.0
            var target = Int((baseOverall + bonus + world.rng.gauss(0, 4)).rounded())
            if age <= 20 { target -= 6 }
            target = clamp(target, 35, 92)
            let level: SquadLevel = i >= 26 && age < 22 ? .reserve : .first
            var p = make(world: &world, position: pos, target: target, age: age, clubId: clubId, level: level)
            p.role = isStarter ? .firstTeam : .rotation
            created.append(p)
        }
        // some reserve / youth players
        for k in 0..<8 {
            let pos = squadTemplate[(k * 3 + 1) % squadTemplate.count]
            let age = k < 4 ? world.rng.int(16...18) : world.rng.int(18...20)
            let target = clamp(Int(baseOverall - 16 - world.rng.range(0, 6)), 30, 75)
            var p = make(world: &world, position: pos, target: target, age: age, clubId: clubId, level: .youth, boost: 6)
            p.role = .prospect
            p.contractEnd = world.date.year + (world.date.month >= 7 ? 1 : 0) + world.rng.int(1...3)
            p.wage = max(150, p.wage / 2)
            created.append(p)
        }
        // key players: top 4 by overall
        let top = created.filter { $0.level != .youth }.sorted { $0.overall > $1.overall }.prefix(4).map { $0.id }
        for var p in created {
            if top.contains(p.id) { p.role = .keyPlayer }
            else if p.level == .reserve { p.role = .backup }
            world.players[p.id] = p
        }
        assignShirtNumbers(world: &world, clubId: clubId)
    }

    static func assignShirtNumbers(world: inout World, clubId: Int) {
        var used = Set<Int>()
        let squad = world.players.dict.values.filter { $0.clubId == clubId && !$0.retired }.sorted { $0.overall > $1.overall }
        let pref: [Position: [Int]] = [.GK: [1, 13, 25, 31], .CB: [4, 5, 6, 15, 23], .RB: [2, 12, 22], .LB: [3, 14, 21], .CDM: [6, 8, 16], .CM: [8, 10, 14, 18, 20], .CAM: [10, 17, 11], .RM: [7, 16], .LM: [11, 19], .RW: [7, 17, 25], .LW: [11, 19, 26], .ST: [9, 19, 20, 24, 29]]
        for p in squad {
            var n = (pref[p.position] ?? []).first { !used.contains($0) } ?? 0
            if n == 0 { n = (30...99).first { !used.contains($0) } ?? 99 }
            used.insert(n)
            world.players[p.id]?.shirt = n
        }
    }

    static func makeStaff(world: inout World, role: StaffRole, clubId: Int, quality: Double) -> Staff {
        let nat = pickNationality(&world.rng)
        let (f, l) = randomName(nat, &world.rng)
        let ability = clamp(Int((quality + world.rng.gauss(0, 2.5)).rounded()), 3, 20)
        let age = world.rng.int(30...64)
        let rep = clamp(ability * 5 + world.rng.int(-8...8), 5, 99)
        let wage = max(300, Int(250 * pow(1.28, Double(ability)) / 50) * 50)
        let s = Staff(id: world.newStaffId(), first: f, last: l, nationality: nat, age: age, role: role, ability: ability, reputation: rep,
                      experience: max(0, age - 28), wage: wage, contractEnd: world.date.year + (world.date.month >= 7 ? 1 : 0) + world.rng.int(1...3), clubId: clubId)
        world.staff[s.id] = s
        return s
    }
}
