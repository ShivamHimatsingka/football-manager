import Foundation

// MARK: - Transfers

enum DealKind: String, Codable { case transfer = "Transfer", loan = "Loan" }
enum OfferStatus: String, Codable {
    case pending = "Awaiting reply", countered = "Counter-offer", accepted = "Fee agreed", rejected = "Rejected"
    case withdrawn = "Withdrawn", completed = "Completed", expired = "Expired", playerTerms = "Negotiating terms"
}

struct TransferOffer: Codable, Identifiable {
    var id: Int
    var playerId: Int
    var buyer: Int
    var seller: Int
    var kind: DealKind
    var fee: Int
    var instalments: Int = 1          // yearly payments
    var appearanceBonus: Int = 0      // paid after 20 apps
    var exchangePlayerId: Int = -1
    var loanEnd: GameDate? = nil
    var wageShare: Int = 100          // % of wage paid by borrower
    var status: OfferStatus = .pending
    var created: GameDate
    var respondBy: GameDate
    var counterFee: Int = 0
    var agreedWage: Int = 0
    var agreedYears: Int = 0
    var signingBonus: Int = 0
    var note: String = ""
    var fromAI: Bool = false          // true if an AI club is bidding for a user player
}

struct Instalment: Codable, Identifiable {
    var id: Int
    var date: GameDate
    var from: Int
    var to: Int
    var amount: Int
    var text: String
}

struct TransferRecord: Codable, Identifiable {
    var id: Int
    var date: GameDate
    var season: Int
    var playerId: Int
    var playerName: String
    var from: Int
    var to: Int
    var fromName: String
    var toName: String
    var fee: Int
    var kind: DealKind
    var overall: Int
}

// MARK: - Inbox & news

enum MessageKind: String, Codable, CaseIterable, Identifiable {
    case transfer = "Transfers", sponsor = "Sponsorship", board = "Board", injury = "Injuries", contract = "Contracts"
    case preview = "Match Previews", result = "Results", complaint = "Player Issues", staff = "Staff", finance = "Finance", competition = "Competition", scouting = "Scouting", general = "General"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .transfer: return "arrow.left.arrow.right"
        case .sponsor: return "signature"
        case .board: return "person.3.fill"
        case .injury: return "cross.case.fill"
        case .contract: return "doc.text.fill"
        case .preview: return "calendar"
        case .result: return "sportscourt.fill"
        case .complaint: return "exclamationmark.bubble.fill"
        case .staff: return "person.2.fill"
        case .finance: return "banknote.fill"
        case .competition: return "trophy.fill"
        case .scouting: return "binoculars.fill"
        case .general: return "envelope.fill"
        }
    }
}

enum MessageAction: Codable, Equatable {
    case none
    case transferOffer(Int)      // incoming offer on user's player
    case counterOffer(Int)       // AI counter to the user's bid
    case playerTerms(Int)        // offer id awaiting contract talks
    case sponsorOffer(Int)
    case renewContract(Int)      // player id
    case player(Int)
    case match(Int)              // fixture id
    case boardFunds(Int)         // amount offered
    case jobOffer(Int)           // club id offering the manager a job
    case staffContract(Int)
    case dismissed
}

struct Message: Codable, Identifiable {
    var id: Int
    var date: GameDate
    var kind: MessageKind
    var sender: String
    var subject: String
    var body: String
    var read = false
    var starred = false
    var action: MessageAction = .none
    var resolved = false
    var urgent = false
}

enum NewsCategory: String, Codable, CaseIterable, Identifiable {
    case match = "Match", transfer = "Transfer", league = "League", club = "Club", finance = "Finance", award = "Awards", injury = "Injuries"
    var id: String { rawValue }
}

struct NewsItem: Codable, Identifiable {
    var id: Int
    var date: GameDate
    var category: NewsCategory
    var headline: String
    var body: String
    var clubIds: [Int]
    var importance: Int = 1
}

// MARK: - Scouting

struct ScoutAssignment: Codable, Identifiable {
    var id: Int
    var scoutId: Int
    var nationality: String       // "Any" for all
    var position: Position?
    var minAge: Int
    var maxAge: Int
    var division: Int             // 0 = any, 1, 2, -1 = free agents
}

struct ScoutReport: Codable, Identifiable {
    var id: Int
    var date: GameDate
    var playerId: Int
    var scoutId: Int
    var stars: Double
    var potentialStars: Double
    var summary: String
    var strengths: [String]
    var weaknesses: [String]
    var recommendation: String
}

struct ScoutingState: Codable {
    var assignments: [ScoutAssignment] = []
    var reports: [ScoutReport] = []
    var knowledge: [Int: Double] = [:]     // playerId -> accuracy 0...1
    var shortlist: [Int] = []
    var nextId = 1
}

// MARK: - Settings stored in the career

enum Difficulty: String, Codable, CaseIterable, Identifiable {
    case easy = "Easy", normal = "Normal", hard = "Hard", legend = "Legend"
    var id: String { rawValue }
    var incomeFactor: Double { switch self { case .easy: return 1.2; case .normal: return 1.0; case .hard: return 0.9; case .legend: return 0.8 } }
    var boardPatience: Double { switch self { case .easy: return 1.3; case .normal: return 1.0; case .hard: return 0.8; case .legend: return 0.65 } }
    var aiSharpness: Double { switch self { case .easy: return 0.85; case .normal: return 1.0; case .hard: return 1.15; case .legend: return 1.3 } }
}

enum SimDetail: String, Codable, CaseIterable, Identifiable {
    case quick = "Quick", standard = "Standard", full = "Full"
    var id: String { rawValue }
    var blurb: String {
        switch self { case .quick: return "Other matches keep only scorers and cards."; case .standard: return "Keep full reports for your division's latest round."; case .full: return "Keep full reports for every match played." }
    }
}

enum GamePhase: String, Codable { case active, dismissed }

// MARK: - The World (everything that is saved)

struct World: Codable {
    var version = 1
    var careerId: String
    var careerName: String
    var managerName: String
    var season: Int
    var startSeason: Int
    var date: GameDate
    var userClubId: Int
    var clubsPerDivision: Int
    var difficulty: Difficulty
    var simDetail: SimDetail = .standard
    var phase: GamePhase = .active

    var clubs: IDMap<Club>
    var players: IDMap<Player>
    var staff: IDMap<Staff>
    var fixtures: [Fixture] = []
    var history: [SeasonSummary] = []
    var books: [Int: FinanceBook] = [:]
    var deals: [SponsorDeal] = []
    var sponsorOffers: [SponsorOffer] = []
    var transferOffers: [TransferOffer] = []
    var instalments: [Instalment] = []
    var transfers: [TransferRecord] = []
    var messages: [Message] = []
    var news: [NewsItem] = []
    var reports: [MatchReport] = []
    var records = Records()
    var scouting = ScoutingState()
    var rng: SeededRNG
    var nextPlayerId = 1
    var nextStaffId = 1
    var nextFixtureId = 1
    var nextMessageId = 1
    var nextNewsId = 1
    var nextOfferId = 1
    var nextDealId = 1
    var nextInstalmentId = 1
    var nextProjectId = 1
    var nextObjectiveId = 1
    var userSeasonResults: [Int] = []
    var seasonEnded = false
    var lastSaveDate: GameDate? = nil
    var matchesPlayedByUser = 0
    var totalDaysPlayed = 0
    var dismissalOffers: [Int] = []
    var prizePaid = false
    var daysSinceAutosave = 0
    var pendingAwards: [AwardEntry] = []
    var usedNames: Set<String> = []
    var realMode = false
    var homeCountry: String? = nil
    var cup: CupState? = nil
    var continental: CupState? = nil
    /// Last season's top four in the top division: next season's Champions Cup entrants.
    var lastTopFour: [Int]? = nil
    var managerStats: ManagerStats? = nil
    var matchesPlayedByUserSeasonStart = 0

    // MARK: lookups
    func leagueName(_ d: Int) -> String {
        if d == 9 { return CupEngine.name(self) }
        if d == 8 { return CupEngine.continentalName }
        if realMode, let c = homeCountry { return RealWorld.leagueName(c, d) }
        return "Division \(d)"
    }
    func isDerby(_ a: Int, _ b: Int) -> Bool { clubs[a]?.rivals.contains(b) ?? false }
    func size(of division: Int) -> Int { clubs.dict.values.filter { $0.division == division }.count }
    func club(_ id: Int) -> Club { clubs[id]! }
    func clubName(_ id: Int) -> String { clubs[id]?.name ?? "Free Agent" }
    func clubShort(_ id: Int) -> String { clubs[id]?.shortName ?? "FA" }
    var userClub: Club { clubs[userClubId]! }
    var userClubName: String { userClub.name }
    func squad(of clubId: Int) -> [Player] {
        players.dict.values.filter { $0.clubId == clubId && !$0.retired }.sorted { $0.overall > $1.overall }
    }
    /// All squads in one pass (use instead of calling squad(of:) in a loop over clubs).
    func allSquads() -> [Int: [Player]] {
        var g: [Int: [Player]] = [:]
        for p in players.dict.values where p.clubId >= 0 && !p.retired { g[p.clubId, default: []].append(p) }
        for k in g.keys { g[k]!.sort { $0.overall > $1.overall } }
        return g
    }
    func clubIds(inDivision d: Int) -> [Int] {
        clubs.dict.values.filter { $0.division == d }.map { $0.id }.sorted()
    }
    func table(_ division: Int) -> [TableRow] {
        Standings.table(division: division, fixtures: fixtures, clubIds: clubIds(inDivision: division))
    }
    func position(of clubId: Int) -> Int {
        let d = club(clubId).division
        return (table(d).firstIndex { $0.clubId == clubId } ?? 0) + 1
    }
    func staffOf(_ clubId: Int, role: StaffRole? = nil) -> [Staff] {
        staff.dict.values.filter { $0.clubId == clubId && (role == nil || $0.role == role!) }.sorted { $0.ability > $1.ability }
    }
    func bestStaff(_ clubId: Int, _ role: StaffRole) -> Int {
        staffOf(clubId, role: role).first?.ability ?? 5
    }
    func seasonLabel() -> String { Fmt.season(season) }
    var summerWindowOpen: Bool { let m = date.month; return m >= 6 && m <= 8 }
    var winterWindowOpen: Bool { date.month == 1 }
    var transferWindowOpen: Bool { summerWindowOpen || winterWindowOpen }
    var nextWindowText: String {
        if transferWindowOpen { return "Transfer window open" }
        let y = date.year
        let next = date.month >= 2 && date.month < 6 ? GameDate(y, 6, 1) : (date.month >= 9 ? GameDate(y + 1, 1, 1) : GameDate(y, 6, 1))
        return "Window opens " + Fmt.date(next)
    }
    func userFixtures() -> [Fixture] { fixtures.filter { $0.involves(userClubId) }.sorted { $0.date < $1.date } }
    func nextUserFixture() -> Fixture? { userFixtures().first { !$0.played } }
    func todaysUserFixture() -> Fixture? { fixtures.first { $0.date == date && !$0.played && $0.involves(userClubId) } }
    func recentResults(for clubId: Int, count: Int = 5) -> [Fixture] {
        Array(fixtures.filter { $0.played && $0.involves(clubId) }.sorted { $0.date > $1.date }.prefix(count))
    }
    func upcoming(for clubId: Int, count: Int = 5) -> [Fixture] {
        Array(fixtures.filter { !$0.played && $0.involves(clubId) }.sorted { $0.date < $1.date }.prefix(count))
    }
    func report(for fixtureId: Int) -> MatchReport? { reports.first { $0.id == fixtureId } }
    /// Every club's team rating from one pass over the players (teamRating(_:) scans them all for each club).
    func teamRatings() -> [Int: Int] {
        var out: [Int: Int] = [:]
        for (id, sq) in allSquads() {
            let top = sq.filter { $0.level != .youth }.prefix(14).map { $0.overall }
            out[id] = top.isEmpty ? 40 : top.reduce(0, +) / top.count
        }
        return out
    }
    func teamRating(_ clubId: Int) -> Int {
        let top = squad(of: clubId).filter { $0.level != .youth }.prefix(14).map { $0.overall }
        guard !top.isEmpty else { return 40 }
        return top.reduce(0, +) / top.count
    }
    func wageBill(_ clubId: Int) -> Int {
        let p = players.dict.values.filter { $0.clubId == clubId && !$0.retired }.reduce(0) { sum, pl in
            // loaned-in players: borrower pays share; loaned-out: parent pays remainder (approximated as full to current club here)
            sum + pl.wage
        }
        return p
    }
    func wageBills() -> [Int: Int] {
        var g: [Int: Int] = [:]
        for p in players.dict.values where p.clubId >= 0 && !p.retired { g[p.clubId, default: 0] += p.wage }
        return g
    }
    func staffWageBill(_ clubId: Int) -> Int { staffOf(clubId).reduce(0) { $0 + $1.wage } }

    // MARK: id generators
    mutating func newPlayerId() -> Int { defer { nextPlayerId += 1 }; return nextPlayerId }
    mutating func newStaffId() -> Int { defer { nextStaffId += 1 }; return nextStaffId }
    mutating func newMessageId() -> Int { defer { nextMessageId += 1 }; return nextMessageId }
    mutating func newOfferId() -> Int { defer { nextOfferId += 1 }; return nextOfferId }
}

struct ManagerStats: Codable {
    var matches = 0, wins = 0, draws = 0, losses = 0, goalsFor = 0, goalsAgainst = 0, titles = 0, promotions = 0, sackings = 0, cupsAndAwards = 0
    var winRate: Double { matches > 0 ? Double(wins) / Double(matches) : 0 }
}

struct SaveMeta: Codable, Identifiable {
    var id: String          // file id
    var careerId: String
    var careerName: String
    var managerName: String
    var clubName: String
    var season: Int
    var date: GameDate
    var savedAt: Date
    var isAuto: Bool
    var division: Int
    var position: Int
}
