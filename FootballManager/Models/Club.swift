import Foundation

// MARK: - Tactics

struct TacticSlot: Codable, Equatable {
    var pos: Position
    var x: Double
    var y: Double
}

enum FormationKind: String, Codable, CaseIterable, Identifiable {
    case f433 = "4-3-3", f4231 = "4-2-3-1", f442 = "4-4-2", f352 = "3-5-2", f343 = "3-4-3", f4141 = "4-1-4-1"
    case f532 = "5-3-2", f451 = "4-5-1", f4321 = "4-3-2-1", f541 = "5-4-1", f4411 = "4-4-1-1", f4222 = "4-2-2-2", custom = "Custom"
    var id: String { rawValue }
    var slots: [TacticSlot] {
        func s(_ p: Position, _ x: Double, _ y: Double) -> TacticSlot { TacticSlot(pos: p, x: x, y: y) }
        let gk = s(.GK, 0.5, 0.05)
        switch self {
        case .f433, .custom: return [gk, s(.LB, 0.12, 0.25), s(.CB, 0.37, 0.22), s(.CB, 0.63, 0.22), s(.RB, 0.88, 0.25), s(.CDM, 0.5, 0.40), s(.CM, 0.3, 0.52), s(.CM, 0.7, 0.52), s(.LW, 0.15, 0.78), s(.ST, 0.5, 0.86), s(.RW, 0.85, 0.78)]
        case .f4231: return [gk, s(.LB, 0.12, 0.25), s(.CB, 0.37, 0.22), s(.CB, 0.63, 0.22), s(.RB, 0.88, 0.25), s(.CDM, 0.36, 0.42), s(.CDM, 0.64, 0.42), s(.LM, 0.15, 0.65), s(.CAM, 0.5, 0.67), s(.RM, 0.85, 0.65), s(.ST, 0.5, 0.88)]
        case .f442: return [gk, s(.LB, 0.12, 0.25), s(.CB, 0.37, 0.22), s(.CB, 0.63, 0.22), s(.RB, 0.88, 0.25), s(.LM, 0.12, 0.55), s(.CM, 0.37, 0.50), s(.CM, 0.63, 0.50), s(.RM, 0.88, 0.55), s(.ST, 0.38, 0.84), s(.ST, 0.62, 0.84)]
        case .f352: return [gk, s(.CB, 0.25, 0.22), s(.CB, 0.5, 0.20), s(.CB, 0.75, 0.22), s(.LM, 0.08, 0.52), s(.CM, 0.3, 0.50), s(.CDM, 0.5, 0.40), s(.CM, 0.7, 0.50), s(.RM, 0.92, 0.52), s(.ST, 0.38, 0.84), s(.ST, 0.62, 0.84)]
        case .f343: return [gk, s(.CB, 0.25, 0.22), s(.CB, 0.5, 0.20), s(.CB, 0.75, 0.22), s(.LM, 0.1, 0.5), s(.CM, 0.38, 0.48), s(.CM, 0.62, 0.48), s(.RM, 0.9, 0.5), s(.LW, 0.18, 0.78), s(.ST, 0.5, 0.86), s(.RW, 0.82, 0.78)]
        case .f4141: return [gk, s(.LB, 0.12, 0.25), s(.CB, 0.37, 0.22), s(.CB, 0.63, 0.22), s(.RB, 0.88, 0.25), s(.CDM, 0.5, 0.38), s(.LM, 0.12, 0.58), s(.CM, 0.38, 0.55), s(.CM, 0.62, 0.55), s(.RM, 0.88, 0.58), s(.ST, 0.5, 0.86)]
        case .f532: return [gk, s(.LB, 0.08, 0.30), s(.CB, 0.28, 0.22), s(.CB, 0.5, 0.20), s(.CB, 0.72, 0.22), s(.RB, 0.92, 0.30), s(.CM, 0.3, 0.50), s(.CDM, 0.5, 0.42), s(.CM, 0.7, 0.50), s(.ST, 0.38, 0.84), s(.ST, 0.62, 0.84)]
        case .f451: return [gk, s(.LB, 0.12, 0.25), s(.CB, 0.37, 0.22), s(.CB, 0.63, 0.22), s(.RB, 0.88, 0.25), s(.LM, 0.1, 0.58), s(.CM, 0.32, 0.5), s(.CDM, 0.5, 0.42), s(.CM, 0.68, 0.5), s(.RM, 0.9, 0.58), s(.ST, 0.5, 0.86)]
        case .f4321: return [gk, s(.LB, 0.12, 0.25), s(.CB, 0.37, 0.22), s(.CB, 0.63, 0.22), s(.RB, 0.88, 0.25), s(.CM, 0.3, 0.45), s(.CDM, 0.5, 0.40), s(.CM, 0.7, 0.45), s(.CAM, 0.3, 0.68), s(.CAM, 0.7, 0.68), s(.ST, 0.5, 0.87)]
        case .f541: return [gk, s(.LB, 0.08, 0.30), s(.CB, 0.28, 0.22), s(.CB, 0.5, 0.20), s(.CB, 0.72, 0.22), s(.RB, 0.92, 0.30), s(.LM, 0.12, 0.55), s(.CM, 0.38, 0.5), s(.CM, 0.62, 0.5), s(.RM, 0.88, 0.55), s(.ST, 0.5, 0.86)]
        case .f4411: return [gk, s(.LB, 0.12, 0.25), s(.CB, 0.37, 0.22), s(.CB, 0.63, 0.22), s(.RB, 0.88, 0.25), s(.LM, 0.12, 0.5), s(.CM, 0.37, 0.46), s(.CM, 0.63, 0.46), s(.RM, 0.88, 0.5), s(.CAM, 0.5, 0.7), s(.ST, 0.5, 0.88)]
        case .f4222: return [gk, s(.LB, 0.12, 0.25), s(.CB, 0.37, 0.22), s(.CB, 0.63, 0.22), s(.RB, 0.88, 0.25), s(.CDM, 0.37, 0.40), s(.CDM, 0.63, 0.40), s(.CAM, 0.25, 0.64), s(.CAM, 0.75, 0.64), s(.ST, 0.4, 0.86), s(.ST, 0.6, 0.86)]
        }
    }
    static var presets: [FormationKind] { allCases.filter { $0 != .custom } }
}

enum Mentality: Int, Codable, CaseIterable, Identifiable {
    case ultraDefensive = -2, defensive = -1, balanced = 0, attacking = 1, ultraAttacking = 2
    var id: Int { rawValue }
    var label: String {
        switch self { case .ultraDefensive: return "Very Defensive"; case .defensive: return "Defensive"; case .balanced: return "Balanced"; case .attacking: return "Attacking"; case .ultraAttacking: return "All-Out Attack" }
    }
}

enum PassingStyle: Int, Codable, CaseIterable, Identifiable {
    case short = 0, mixed = 1, direct = 2
    var id: Int { rawValue }
    var label: String { ["Short Passing", "Mixed", "Direct / Long"][rawValue] }
}

struct SavedFormation: Codable, Identifiable, Equatable {
    var id: Int
    var name: String
    var slots: [TacticSlot]
}

struct Tactics: Codable, Equatable {
    var formation: FormationKind = .f433
    var customName: String? = nil
    var captainId: Int? = nil
    var penaltyTakerId: Int? = nil
    var slots: [TacticSlot] = FormationKind.f433.slots
    var mentality: Mentality = .balanced
    var defensiveLine: Int = 3      // 1 deep ... 5 very high
    var pressing: Int = 3
    var passing: PassingStyle = .mixed
    var tempo: Int = 3
    var width: Int = 3
    var counterAttack = false
    var possessionPlay = false
    var directFootball = false
    var highPress = false
    var lowBlock = false

    mutating func setFormation(_ f: FormationKind) {
        formation = f
        if f != .custom { slots = f.slots; customName = nil }
    }
    /// e.g. "4-3-3" counted from where the slots actually are (so custom shapes get a real name)
    var derivedName: String {
        var d = 0, m = 0, a = 0
        for s in slots where s.pos != .GK { if s.y < 0.34 { d += 1 } else if s.y < 0.74 { m += 1 } else { a += 1 } }
        return "\(d)-\(m)-\(a)"
    }
    var shapeName: String { formation == .custom ? (customName ?? derivedName) + " (custom)" : formation.rawValue }
    mutating func applyStyle(_ s: PlayStyle) {
        counterAttack = false; possessionPlay = false; directFootball = false; highPress = false; lowBlock = false
        switch s {
        case .balanced: mentality = .balanced; defensiveLine = 3; pressing = 3; passing = .mixed; tempo = 3; width = 3
        case .possession: possessionPlay = true; mentality = .attacking; defensiveLine = 4; pressing = 3; passing = .short; tempo = 2; width = 3
        case .counter: counterAttack = true; mentality = .defensive; defensiveLine = 2; pressing = 2; passing = .direct; tempo = 4; width = 3
        case .direct: directFootball = true; mentality = .balanced; defensiveLine = 3; pressing = 3; passing = .direct; tempo = 4; width = 4
        case .highPress: highPress = true; mentality = .attacking; defensiveLine = 5; pressing = 5; passing = .short; tempo = 4; width = 3
        case .lowBlock: lowBlock = true; mentality = .defensive; defensiveLine = 1; pressing = 1; passing = .direct; tempo = 2; width = 2
        }
    }
    static func preset(_ f: FormationKind, _ s: PlayStyle) -> Tactics {
        var t = Tactics(); t.setFormation(f); t.applyStyle(s); return t
    }
}

enum PlayStyle: String, CaseIterable, Identifiable {
    case balanced = "Balanced", possession = "Possession", counter = "Counter-Attack", direct = "Direct", highPress = "High Press", lowBlock = "Low Block"
    var id: String { rawValue }
}

// MARK: - Staff

enum StaffRole: String, Codable, CaseIterable, Identifiable {
    case assistant = "Assistant Manager", coach = "First-Team Coach", gkCoach = "Goalkeeping Coach", fitness = "Fitness Coach"
    case scout = "Scout", physio = "Physio", youth = "Head of Youth Development", finance = "Finance Director"
    var id: String { rawValue }
    var blurb: String {
        switch self {
        case .assistant: return "Improves team chemistry and tactical familiarity."
        case .coach: return "Speeds up player development in training."
        case .gkCoach: return "Develops goalkeepers."
        case .fitness: return "Faster fitness recovery and fewer injuries."
        case .scout: return "Finds players and improves report accuracy."
        case .physio: return "Shortens injury layoffs."
        case .youth: return "Raises the quality of youth intake."
        case .finance: return "Trims costs and strengthens sponsorship talks."
        }
    }
    /// Wanted count in a standard club
    var standardCount: Int {
        switch self { case .coach: return 2; case .scout: return 2; default: return 1 }
    }
}

struct Staff: Codable, Identifiable {
    var id: Int
    var first: String
    var last: String
    var nationality: String
    var age: Int
    var role: StaffRole
    var ability: Int          // 1-20
    var reputation: Int       // 1-100
    var experience: Int       // years
    var wage: Int             // weekly
    var contractEnd: Int      // year (30 June)
    var clubId: Int           // -1 = available
    var real: Bool? = nil     // name/age/nationality taken from a real source
    var name: String { first + " " + last }
}

// MARK: - Manager & Board

struct ManagerProfile: Codable {
    var name: String
    var ability: Int       // 1-20
    var reputation: Int
    var preferredFormation: FormationKind
    var preferredStyle: String
    var since: GameDate
}

enum ObjectiveKind: String, Codable { case leaguePosition, promotion, avoidRelegation, winLeague, wageBudget, profit, youth, continental }
enum ObjectiveStatus: String, Codable { case active, achieved, failed }

struct Objective: Codable, Identifiable {
    var id: Int
    var kind: ObjectiveKind
    var target: Int
    var text: String
    var status: ObjectiveStatus = .active
    var important: Bool = true
}

struct Board: Codable {
    var confidence: Double = 65
    var ownerName: String = ""
    var ownerWealth: Int = 50     // 1-100
    var ambition: Int = 50        // 1-100
    var patience: Int = 50
    var objectives: [Objective] = []
    var warnings: Int = 0
    var fanMood: Double = 65
    var ownerReal: Bool? = nil
    var lastFundsRequest: GameDate? = nil
    var lowStreak: Int = 0
    var youthAppsTarget = 0
}

enum AIStyle: String, Codable, CaseIterable {
    case youthDeveloper = "Youth Developer", bigSpender = "Big Spender", stable = "Financially Prudent", balanced = "Balanced", dealer = "Wheeler-Dealer"
    var blurb: String {
        switch self {
        case .youthDeveloper: return "Invests in the academy and sells talent at a profit."
        case .bigSpender: return "Pays top fees and wages to chase success."
        case .stable: return "Keeps wage bills low and avoids debt."
        case .balanced: return "Mixes experience with youth, spends sensibly."
        case .dealer: return "Buys and sells constantly looking for margins."
        }
    }
}

enum ProjectKind: String, Codable, CaseIterable, Identifiable {
    case stadium = "Stadium Expansion", training = "Training Facilities", youth = "Youth Academy", scouting = "Scouting Network", medical = "Medical Centre", commercial = "Commercial Development"
    var id: String { rawValue }
    var icon: String {
        switch self { case .stadium: return "building.2"; case .training: return "figure.run"; case .youth: return "graduationcap"; case .scouting: return "binoculars"; case .medical: return "cross.case"; case .commercial: return "bag" }
    }
    var benefit: String {
        switch self {
        case .stadium: return "+5,000 seats: more matchday revenue when demand is high."
        case .training: return "Faster player development and quicker recovery."
        case .youth: return "Better academy intake and higher-potential prospects."
        case .scouting: return "Broader scouting reach and more accurate reports."
        case .medical: return "Fewer injuries and shorter layoffs."
        case .commercial: return "More merchandise sales and stronger sponsorship offers."
        }
    }
}

struct ClubProject: Codable, Identifiable {
    var id: Int
    var kind: ProjectKind
    var cost: Int
    var start: GameDate
    var end: GameDate
    var newLevel: Int
}

struct Honour: Codable, Identifiable {
    var id: Int { season * 10 + tier }
    var season: Int
    var tier: Int
    var title: String
}

struct Club: Codable, Identifiable {
    var id: Int
    var name: String
    var shortName: String
    var city: String
    var founded: Int
    var stadiumName: String
    var capacity: Int
    var colorA: Int
    var colorB: Int
    var crestStyle: Int
    var country: String? = nil
    /// The ground's own name while a naming-rights deal has renamed it.
    var homeGround: String? = nil
    var division: Int            // 1, 2 = the user's league pyramid; 3 = clubs abroad (traded with, not simulated)
    var reputation: Int
    var fanbase: Int
    var avgAttendance: Int
    var ticketPrice: Int
    var seasonTicketHolders: Int
    var trainingLevel: Int
    var youthLevel: Int
    var medicalLevel: Int
    var scoutingLevel: Int
    var commercialLevel: Int
    var balance: Int
    var transferBudget: Int
    var wageBudget: Int
    var debt: Int
    var style: AIStyle
    var identity: String
    var tactics: Tactics
    var lineup: [Int] = []
    var bench: [Int] = []
    var manager: ManagerProfile
    var board: Board
    var chemistry: Double = 60
    var honours: [Honour] = []
    var rivals: [Int] = []
    var projects: [ClubProject] = []
    var trainingFocus: TrainingFocus = .balanced
    var trainingIntensity: Int = 2
    var form: [String] = []            // last results "W","D","L"
    var lastSeasonProfit: Int = 0
    var lastSeasonPosition: Int = 0
    var seasonStartBalance: Int = 0
    var titles: Int = 0
    var bestFinish: Int = 99
    var autoPick = true
    var savedFormations: [SavedFormation]? = nil
    var lastXI: [Int] = []
    var fanSatisfaction: Double = 65
    var ticketHolders: Int { seasonTicketHolders }
}

enum TrainingFocus: String, Codable, CaseIterable, Identifiable {
    case balanced = "Balanced", attacking = "Attacking", defending = "Defending", technical = "Technical", physical = "Physical", goalkeeping = "Goalkeeping"
    var id: String { rawValue }
    var attrs: [Attr] {
        switch self {
        case .balanced: return Attr.outfield
        case .attacking: return [.shooting, .finishing, .dribbling, .positioning, .composure, .vision, .crossing]
        case .defending: return [.tackling, .marking, .positioning, .heading, .jumping, .strength, .decisions]
        case .technical: return [.passing, .dribbling, .vision, .shooting, .crossing, .composure, .decisions]
        case .physical: return [.pace, .acceleration, .stamina, .strength, .jumping, .workRate]
        case .goalkeeping: return Attr.keeping
        }
    }
}

extension Club {
    /// Top-flight style income (division 1, or a big club abroad).
    var topTier: Bool { division == 1 || (division == 3 && reputation >= 50) }
    var isAbroad: Bool { division == 3 }
}
