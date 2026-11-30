import Foundation

enum Line: Int, Codable { case gk, def, mid, att }

enum Position: String, Codable, CaseIterable, Identifiable {
    case GK, RB, CB, LB, CDM, CM, CAM, RM, LM, RW, LW, ST
    var id: String { rawValue }
    var line: Line {
        switch self {
        case .GK: return .gk
        case .RB, .CB, .LB: return .def
        case .CDM, .CM, .CAM, .RM, .LM: return .mid
        case .RW, .LW, .ST: return .att
        }
    }
    /// x: 0 left → 1 right, y: 0 own goal → 1 opposition goal
    var coord: (x: Double, y: Double) {
        switch self {
        case .GK: return (0.5, 0.0)
        case .RB: return (0.9, 0.2)
        case .CB: return (0.5, 0.18)
        case .LB: return (0.1, 0.2)
        case .CDM: return (0.5, 0.35)
        case .CM: return (0.5, 0.5)
        case .CAM: return (0.5, 0.65)
        case .RM: return (0.9, 0.5)
        case .LM: return (0.1, 0.5)
        case .RW: return (0.9, 0.75)
        case .LW: return (0.1, 0.75)
        case .ST: return (0.5, 0.9)
        }
    }
    var fullName: String {
        switch self {
        case .GK: return "Goalkeeper"
        case .RB: return "Right Back"
        case .CB: return "Centre Back"
        case .LB: return "Left Back"
        case .CDM: return "Defensive Midfielder"
        case .CM: return "Central Midfielder"
        case .CAM: return "Attacking Midfielder"
        case .RM: return "Right Midfielder"
        case .LM: return "Left Midfielder"
        case .RW: return "Right Winger"
        case .LW: return "Left Winger"
        case .ST: return "Striker"
        }
    }
    static func distance(_ a: Position, _ b: Position) -> Double {
        let p = a.coord, q = b.coord
        return sqrt((p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y))
    }
}

enum AttrGroup: String { case physical = "Physical", technical = "Technical", mental = "Mental", goalkeeping = "Goalkeeping" }

enum Attr: Int, CaseIterable, Codable {
    case pace, acceleration, shooting, finishing, passing, vision, dribbling, crossing, tackling, marking
    case positioning, strength, stamina, decisions, composure, heading, jumping, workRate
    case gkReflexes, gkHandling, gkPositioning, gkDistribution
    var label: String {
        switch self {
        case .pace: return "Pace"
        case .acceleration: return "Acceleration"
        case .shooting: return "Shooting"
        case .finishing: return "Finishing"
        case .passing: return "Passing"
        case .vision: return "Vision"
        case .dribbling: return "Dribbling"
        case .crossing: return "Crossing"
        case .tackling: return "Tackling"
        case .marking: return "Marking"
        case .positioning: return "Positioning"
        case .strength: return "Strength"
        case .stamina: return "Stamina"
        case .decisions: return "Decisions"
        case .composure: return "Composure"
        case .heading: return "Heading"
        case .jumping: return "Jumping"
        case .workRate: return "Work Rate"
        case .gkReflexes: return "Reflexes"
        case .gkHandling: return "Handling"
        case .gkPositioning: return "GK Positioning"
        case .gkDistribution: return "Distribution"
        }
    }
    var group: AttrGroup {
        switch self {
        case .pace, .acceleration, .strength, .stamina, .jumping: return .physical
        case .shooting, .finishing, .passing, .dribbling, .crossing, .tackling, .heading: return .technical
        case .vision, .marking, .positioning, .decisions, .composure, .workRate: return .mental
        default: return .goalkeeping
        }
    }
    static let physicalSet: [Attr] = [.pace, .acceleration, .strength, .stamina, .jumping]
    static let outfield: [Attr] = Attr.allCases.filter { $0.group != .goalkeeping }
    static let keeping: [Attr] = [.gkReflexes, .gkHandling, .gkPositioning, .gkDistribution]
}

struct Attributes: Codable, Equatable {
    var v: [Int]
    init(_ fill: Int = 50) { v = Array(repeating: fill, count: Attr.allCases.count) }
    subscript(a: Attr) -> Int {
        get { v[a.rawValue] }
        set { v[a.rawValue] = min(99, max(1, newValue)) }
    }
}

extension Position {
    /// Attribute weights used to compute the rating at this position.
    var weights: [(Attr, Double)] {
        switch self {
        case .GK: return [(.gkReflexes, 0.30), (.gkHandling, 0.25), (.gkPositioning, 0.25), (.gkDistribution, 0.08), (.composure, 0.06), (.decisions, 0.06)]
        case .CB: return [(.tackling, 0.18), (.marking, 0.18), (.positioning, 0.12), (.heading, 0.12), (.strength, 0.12), (.jumping, 0.08), (.pace, 0.06), (.decisions, 0.07), (.composure, 0.07)]
        case .RB, .LB: return [(.pace, 0.12), (.acceleration, 0.08), (.tackling, 0.14), (.marking, 0.10), (.crossing, 0.10), (.stamina, 0.12), (.positioning, 0.08), (.workRate, 0.08), (.dribbling, 0.06), (.passing, 0.06), (.decisions, 0.06)]
        case .CDM: return [(.tackling, 0.17), (.marking, 0.10), (.positioning, 0.12), (.passing, 0.13), (.stamina, 0.12), (.strength, 0.09), (.workRate, 0.09), (.decisions, 0.12), (.vision, 0.06)]
        case .CM: return [(.passing, 0.18), (.vision, 0.12), (.stamina, 0.10), (.decisions, 0.10), (.dribbling, 0.10), (.tackling, 0.08), (.workRate, 0.08), (.positioning, 0.08), (.composure, 0.08), (.shooting, 0.08)]
        case .CAM: return [(.passing, 0.16), (.vision, 0.18), (.dribbling, 0.15), (.shooting, 0.10), (.decisions, 0.10), (.composure, 0.08), (.finishing, 0.08), (.acceleration, 0.08), (.positioning, 0.07)]
        case .RM, .LM: return [(.pace, 0.12), (.acceleration, 0.10), (.crossing, 0.14), (.dribbling, 0.14), (.passing, 0.12), (.stamina, 0.10), (.workRate, 0.08), (.vision, 0.08), (.shooting, 0.06), (.decisions, 0.06)]
        case .RW, .LW: return [(.pace, 0.15), (.acceleration, 0.13), (.dribbling, 0.17), (.crossing, 0.12), (.finishing, 0.10), (.shooting, 0.08), (.passing, 0.08), (.vision, 0.07), (.composure, 0.05), (.decisions, 0.05)]
        case .ST: return [(.finishing, 0.22), (.shooting, 0.12), (.positioning, 0.14), (.pace, 0.10), (.acceleration, 0.06), (.strength, 0.08), (.heading, 0.08), (.composure, 0.08), (.dribbling, 0.06), (.decisions, 0.03), (.jumping, 0.03)]
        }
    }
}

extension Attributes {
    func rating(at pos: Position) -> Double {
        var s = 0.0, w = 0.0
        for (a, wt) in pos.weights { s += Double(self[a]) * wt; w += wt }
        return s / w
    }
}

enum Foot: String, Codable, CaseIterable { case left = "Left", right = "Right", both = "Both" }

enum Personality: String, Codable, CaseIterable {
    case professional = "Professional", ambitious = "Ambitious", loyal = "Loyal", determined = "Determined"
    case temperamental = "Temperamental", mercenary = "Mercenary", leader = "Leader", laidBack = "Laid-back"
    var blurb: String {
        switch self {
        case .professional: return "Consistent, trains hard, stable morale."
        case .ambitious: return "Wants to play for big clubs and win trophies."
        case .loyal: return "Rarely complains and accepts fair contracts."
        case .determined: return "Fights for every ball; develops faster."
        case .temperamental: return "Prone to cards and morale swings."
        case .mercenary: return "Demands top wages; follows the money."
        case .leader: return "Boosts team chemistry on and off the pitch."
        case .laidBack: return "Inconsistent effort in training."
        }
    }
}

enum SquadRole: String, Codable, CaseIterable, Identifiable {
    case keyPlayer = "Key Player", firstTeam = "First Team", rotation = "Rotation", backup = "Backup", prospect = "Prospect", surplus = "Surplus"
    var id: String { rawValue }
    /// Expected share of minutes (0-1)
    var expectedShare: Double {
        switch self { case .keyPlayer: return 0.85; case .firstTeam: return 0.65; case .rotation: return 0.35; case .backup: return 0.15; case .prospect: return 0.1; case .surplus: return 0 }
    }
    var wageFactor: Double {
        switch self { case .keyPlayer: return 1.25; case .firstTeam: return 1.0; case .rotation: return 0.85; case .backup: return 0.7; case .prospect: return 0.5; case .surplus: return 0.6 }
    }
}

enum SquadLevel: String, Codable, CaseIterable, Identifiable {
    case first = "First Team", reserve = "Reserves", youth = "Youth Team"
    var id: String { rawValue }
}

enum PlayerInstruction: String, Codable, CaseIterable, Identifiable {
    case none = "No Instruction", stayBack = "Stay Back", getForward = "Get Forward", shootMore = "Shoot More"
    case passMore = "Hold Up Ball", runWide = "Hug Touchline", cutInside = "Cut Inside", tackleHarder = "Tackle Harder", markTight = "Mark Tightly", longShots = "Try Long Shots"
    var id: String { rawValue }
}

struct PlayerStats: Codable, Equatable {
    var apps = 0, goals = 0, assists = 0, cleanSheets = 0, yellow = 0, red = 0, minutes = 0, motm = 0, shots = 0
    var ratingSum = 0.0
    var avgRating: Double { apps > 0 ? ratingSum / Double(apps) : 0 }
    mutating func add(_ o: PlayerStats) {
        apps += o.apps; goals += o.goals; assists += o.assists; cleanSheets += o.cleanSheets
        yellow += o.yellow; red += o.red; minutes += o.minutes; motm += o.motm; shots += o.shots; ratingSum += o.ratingSum
    }
}

struct SeasonLine: Codable, Identifiable {
    var id: Int { season * 1000 + clubId }
    var season: Int
    var clubId: Int
    var clubName: String
    var stats: PlayerStats
    var overall: Int
}

struct Look: Codable, Equatable {
    var skin = 1        // 0 very light ... 5 dark
    var hairStyle = 1   // 0 bald,1 short,2 buzz,3 curly,4 afro,5 long,6 bun,7 slick
    var hairColor = 1   // 0 black,1 dark brown,2 brown,3 blond,4 red,5 grey
    var beard = 0       // 0 none,1 stubble,2 full
    var real = false
}

struct Player: Codable, Identifiable {
    var id: Int
    var first: String
    var last: String
    var nationality: String
    var dob: GameDate
    var position: Position
    var altPositions: [Position] = []
    var foot: Foot
    var attrs: Attributes
    var overall: Int
    var potential: Int
    var value: Int
    var wage: Int
    var contractEnd: Int          // contract runs until 30 June of this year
    var morale: Double = 70
    var fitness: Double = 100
    var sharpness: Double = 60
    var form: Double = 6.5
    var personality: Personality
    var clubId: Int               // -1 = free agent
    var parentClubId: Int? = nil  // owner when on loan
    var loanEnd: GameDate? = nil
    var role: SquadRole = .rotation
    var level: SquadLevel = .first
    var injuredUntil: GameDate? = nil
    var injuryName: String? = nil
    var suspended: Int = 0
    var yellowAccum: Int = 0
    var transferListed = false
    var loanListed = false
    var instruction: PlayerInstruction = .none
    var shirt: Int = 0
    var stats = PlayerStats()
    var career = PlayerStats()
    var history: [SeasonLine] = []
    var retired = false
    var injuryProne: Int = 8
    var devAccum: Double = 0
    var growth: Double = 1.0
    var recentRatings: [Double] = []
    var unhappy = false
    var monthMinutes = 0
    var joinedClub: GameDate = GameDate(2000, 1, 1)
    var wantsNewContract = false
    var bonusAppsLeft = 0         // appearance add-on tracking
    var bonusAmount = 0
    var bonusToClub = -1
    var look = Look()
    var isReal = false
    var isGoalkeeper: Bool { position == .GK }
    var name: String { first + " " + last }
    var shortName: String { first.isEmpty ? last : String(first.prefix(1)) + ". " + last }
    func age(on d: GameDate) -> Int {
        let a = d.ymd, b = dob.ymd
        var age = a.y - b.y
        if (a.m, a.d) < (b.m, b.d) { age -= 1 }
        return age
    }
    func isInjured(_ d: GameDate) -> Bool { if let u = injuredUntil { return u > d }; return false }
    func isAvailable(_ d: GameDate) -> Bool { !isInjured(d) && suspended == 0 && !retired }
    func fit(at pos: Position) -> Double {
        if pos == position || altPositions.contains(pos) { return 1.0 }
        if pos == .GK || position == .GK { return 0.30 }
        let dd = min(Position.distance(pos, position), altPositions.map { Position.distance(pos, $0) }.min() ?? 9)
        return max(0.6, 1.0 - dd * 0.32)
    }
    func rating(at pos: Position) -> Double { attrs.rating(at: pos) * fit(at: pos) }
    mutating func recalc() {
        overall = Int(attrs.rating(at: position).rounded())
        if overall > potential { potential = overall }
    }
    var isOnLoan: Bool { parentClubId != nil }
}
