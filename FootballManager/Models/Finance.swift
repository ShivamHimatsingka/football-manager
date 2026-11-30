import Foundation

enum FinCat: String, Codable, CaseIterable, Identifiable {
    // income
    case tickets = "Ticket Sales", seasonTickets = "Season Tickets", merchandise = "Merchandise", broadcasting = "Broadcasting"
    case prizeMoney = "Prize Money", sponsorship = "Sponsorship", transferIncome = "Transfer Income", friendly = "Friendly Matches", boardFunds = "Board Funds", loanIncome = "Loan Fees"
    // expense
    case playerWages = "Player Wages", staffWages = "Staff Wages", transferFees = "Transfer Fees", bonuses = "Player Bonuses"
    case stadium = "Stadium Maintenance", training = "Training Facilities", youthAcademy = "Youth Academy", scouting = "Scouting", medical = "Medical Department"
    case operations = "Operations", construction = "Construction Projects", interest = "Debt Interest", loanFees = "Loan Fees Paid", compensation = "Contract Settlements"
    var id: String { rawValue }
    var isIncome: Bool {
        switch self {
        case .tickets, .seasonTickets, .merchandise, .broadcasting, .prizeMoney, .sponsorship, .transferIncome, .friendly, .boardFunds, .loanIncome: return true
        default: return false
        }
    }
    static var incomeCats: [FinCat] { allCases.filter { $0.isIncome } }
    static var expenseCats: [FinCat] { allCases.filter { !$0.isIncome } }
}

struct Transaction: Codable, Identifiable {
    var id: Int
    var date: GameDate
    var cat: FinCat
    var amount: Int          // signed: + income, - expense
    var text: String
}

struct MonthlyLine: Codable, Identifiable {
    var id: Int { key }
    var key: Int
    var items: [String: Int] = [:]    // category raw -> signed total
    var income: Int { items.filter { FinCat(rawValue: $0.key)?.isIncome == true }.values.reduce(0, +) }
    var expense: Int { -items.filter { FinCat(rawValue: $0.key)?.isIncome == false }.values.reduce(0, +) }
    var net: Int { income - expense }
}

struct FinanceBook: Codable {
    var monthly: [MonthlyLine] = []
    var transactions: [Transaction] = []
    var nextTx = 1
    var maxTx = 400

    mutating func post(_ cat: FinCat, _ amount: Int, _ date: GameDate, _ text: String) {
        guard amount != 0 else { return }
        let signed = cat.isIncome ? abs(amount) : -abs(amount)
        let key = date.monthKey
        if let i = monthly.lastIndex(where: { $0.key == key }) {
            monthly[i].items[cat.rawValue, default: 0] += signed
        } else {
            var l = MonthlyLine(key: key); l.items[cat.rawValue] = signed
            monthly.append(l)
            monthly.sort { $0.key < $1.key }
            if monthly.count > 96 { monthly.removeFirst(monthly.count - 96) }
        }
        transactions.append(Transaction(id: nextTx, date: date, cat: cat, amount: signed, text: text))
        nextTx += 1
        if transactions.count > maxTx { transactions.removeFirst(transactions.count - maxTx) }
    }
    func line(_ key: Int) -> MonthlyLine? { monthly.first { $0.key == key } }
    func total(for cat: FinCat, since key: Int) -> Int { monthly.filter { $0.key >= key }.reduce(0) { $0 + ($1.items[cat.rawValue] ?? 0) } }
    func income(since key: Int) -> Int { monthly.filter { $0.key >= key }.reduce(0) { $0 + $1.income } }
    func expense(since key: Int) -> Int { monthly.filter { $0.key >= key }.reduce(0) { $0 + $1.expense } }
}

// MARK: - Sponsorship

enum SponsorSlot: String, Codable, CaseIterable, Identifiable {
    case mainShirt = "Main Shirt Sponsor", sleeve = "Sleeve Sponsor", kit = "Kit Manufacturer", stadium = "Stadium Naming Rights"
    case training = "Training Kit Sponsor", secondary = "Secondary Sponsor"
    var id: String { rawValue }
    var weight: Double {
        switch self { case .mainShirt: return 1.0; case .sleeve: return 0.32; case .kit: return 0.65; case .stadium: return 0.75; case .training: return 0.14; case .secondary: return 0.18 }
    }
    var maxCount: Int { self == .secondary ? 3 : 1 }
    var icon: String {
        switch self { case .mainShirt: return "tshirt"; case .sleeve: return "hand.raised"; case .kit: return "figure.soccer"; case .stadium: return "building.columns"; case .training: return "figure.run"; case .secondary: return "rectangle.stack" }
    }
}

enum BonusKind: String, Codable {
    case titleWin = "Win the league", topThree = "Finish in the top three", promotion = "Win promotion", survival = "Avoid relegation", perWin = "Each league win", cleanSweep = "Reach 60 points"
}

struct SponsorBonus: Codable, Identifiable {
    var id: Int { kind.hashValue ^ amount }
    var kind: BonusKind
    var amount: Int
}

struct SponsorDeal: Codable, Identifiable {
    var id: Int
    var clubId: Int
    var slot: SponsorSlot
    var sponsor: String
    var annual: Int
    var start: GameDate
    var end: GameDate
    var signingBonus: Int
    var bonuses: [SponsorBonus]
    var conditions: [String]
    var renewalDate: GameDate { end.adding(days: -60) }
    var yearsLeft: Double { Double(max(0, end.day - 0)) / 365.0 }
}

struct SponsorOffer: Codable, Identifiable {
    var id: Int
    var clubId: Int
    var slot: SponsorSlot
    var sponsor: String
    var annual: Int
    var years: Int
    var signingBonus: Int
    var bonuses: [SponsorBonus]
    var conditions: [String]
    var expires: GameDate
    var maxAnnual: Int          // hidden ceiling the sponsor will pay
    var preferredYears: Int
    var round: Int = 0
    var walkedAway = false
    var isRenewal = false
    var note: String = ""
}
