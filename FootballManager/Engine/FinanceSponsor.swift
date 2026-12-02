import Foundation

extension World {
    func incomeFactor(_ clubId: Int) -> Double { clubId == userClubId ? difficulty.incomeFactor : 1.0 }
}

enum Fin {
    /// Records a transaction and updates the club's bank balance. `amount` magnitude is used; category decides sign.
    static func post(_ w: inout World, _ clubId: Int, _ cat: FinCat, _ amount: Int, _ text: String) {
        guard clubId >= 0, w.clubs[clubId] != nil, amount != 0 else { return }
        let a = abs(amount)
        w.clubs[clubId]!.balance += cat.isIncome ? a : -a
        if w.books[clubId] == nil { w.books[clubId] = FinanceBook() }
        if clubId != w.userClubId { w.books[clubId]!.maxTx = 120 } else { w.books[clubId]!.maxTx = 4000 }
        w.books[clubId]!.post(cat, a, w.date, text)
    }

    static func annualBroadcast(_ w: World, _ c: Club) -> Int {
        let base = c.topTier ? 6_000_000 + c.reputation * 60_000 : 1_500_000 + c.reputation * 15_000
        return Int(Double(base) * w.incomeFactor(c.id))
    }

    static func monthlyCosts(_ w: World, _ c: Club, wageBill: Int? = nil) -> [(FinCat, Int)] {
        let fd = 1 - Double(w.bestStaff(c.id, .finance)) * 0.004
        let wages = (wageBill ?? w.wageBill(c.id)) * 52 / 12
        return [
            (.playerWages, wages),
            (.staffWages, w.staffWageBill(c.id) * 52 / 12),
            (.stadium, Int(Double(c.capacity * 45 / 12) * fd)),
            (.training, Int(Double(c.trainingLevel * 40_000 / 12) * fd)),
            (.youthAcademy, Int(Double(c.youthLevel * 35_000 / 12) * fd)),
            (.scouting, Int(Double(c.scoutingLevel * 20_000 / 12) * fd)),
            (.medical, Int(Double(c.medicalLevel * 30_000 / 12) * fd)),
            (.operations, Int(Double(wages) * 0.05 + Double(c.reputation) * 6_000 / 12 * fd))
        ]
    }

    static func monthlyIncomeEstimate(_ w: World, _ c: Club) -> Int {
        let spons = w.deals.filter { $0.clubId == c.id }.reduce(0) { $0 + $1.annual } / 12
        let merch = Int(Double(c.fanbase) * 0.2 * (0.6 + Double(c.commercialLevel) / 20) * (0.7 + c.fanSatisfaction / 200) / 12 * w.incomeFactor(c.id))
        return spons + merch + annualBroadcast(w, c) / 12
    }

    /// Runs on the 1st of every month for every club.
    static func monthly(_ w: inout World) {
        let bills = w.wageBills()
        for c in w.clubs.all {
            let id = c.id
            let wb = bills[id] ?? 0
            for (cat, amt) in monthlyCosts(w, c, wageBill: wb) { post(&w, id, cat, amt, cat.rawValue + " – " + GameDate.monthNames[(w.date.month + 10) % 12]) }
            for d in w.deals where d.clubId == id { post(&w, id, .sponsorship, d.annual / 12, "\(d.sponsor) (\(d.slot.rawValue))") }
            post(&w, id, .merchandise, Int(Double(c.fanbase) * 0.2 * (0.6 + Double(c.commercialLevel) / 20) * (0.7 + c.fanSatisfaction / 200) / 12 * w.incomeFactor(id)), "Merchandise sales")
            post(&w, id, .broadcasting, annualBroadcast(w, c) / 12, "Broadcasting revenue")
            let cc = w.club(id)
            if cc.debt > 0 {
                post(&w, id, .interest, cc.debt / 200, "Interest on club debt")
                if cc.balance > cc.debt / 2 + 1_000_000 {
                    let pay = min(cc.debt, cc.balance / 10)
                    w.clubs[id]!.debt -= pay; w.clubs[id]!.balance -= pay
                }
            }
            if cc.balance < 0 { post(&w, id, .interest, -cc.balance / 100, "Overdraft interest") }
            // AI rescue funding so the world never collapses
            if id != w.userClubId && w.club(id).balance < -(wb * 8) {
                let inject = Int(Double(-w.club(id).balance) * 1.3) + 1_000_000
                post(&w, id, .boardFunds, inject, "Owner funds injection")
                if w.rng.chance(0.3) { News.post(&w, .finance, "\(c.name) owner steps in with \(Fmt.money(inject))", "Financial pressure forced the owner to inject cash into \(c.name).", [id]) }
            }
            if id != w.userClubId && w.club(id).balance < 0 && w.club(id).debt < wb * 30 { w.clubs[id]!.debt += abs(w.club(id).balance) / 4 }
            // construction
            for p in w.club(id).projects where p.end <= w.date { completeProject(&w, id, p) }
        }
        // financial report for the user
        let id = w.userClubId
        let key = w.date.monthKey - 1
        if let line = w.books[id]?.line(key) {
            let c = w.club(id)
            Inbox.send(&w, .finance, "Finance Director", "Financial report: \(Fmt.monthYear(key))",
                       "Income: \(Fmt.money(line.income))\nExpenditure: \(Fmt.money(line.expense))\nNet: \(Fmt.money(line.net))\n\nBank balance: \(Fmt.money(c.balance))\nWage bill: \(Fmt.money(w.wageBill(id)))/week against a budget of \(Fmt.money(c.wageBudget)).\nStatus: \(status(w, c).0)")
        }
    }

    static func status(_ w: World, _ c: Club) -> (String, Int) {
        let wb = w.wageBill(c.id) * 52
        if c.balance < -wb / 2 { return ("Crisis", 0) }
        if c.balance < 0 { return ("Overdrawn", 1) }
        if c.debt > wb { return ("Heavily indebted", 1) }
        if c.balance < wb / 10 { return ("Tight", 2) }
        if c.balance > wb / 2 { return ("Strong", 4) }
        return ("Stable", 3)
    }

    static func upgradeCost(_ kind: ProjectKind, current: Int, capacity: Int) -> (cost: Int, days: Int, newLevel: Int) {
        switch kind {
        case .stadium: return (5_000 * 4_000 + current * 0, 240, capacity + 5000)
        default: return (Int(400_000 * pow(1.3, Double(current))), 120 + current * 6, current + 1)
        }
    }

    static func startProject(_ w: inout World, clubId: Int, kind: ProjectKind) -> String? {
        let c = w.club(clubId)
        if c.projects.contains(where: { $0.kind == kind }) { return "A \(kind.rawValue.lowercased()) project is already under way." }
        let cur: Int
        switch kind { case .stadium: cur = c.capacity; case .training: cur = c.trainingLevel; case .youth: cur = c.youthLevel; case .scouting: cur = c.scoutingLevel; case .medical: cur = c.medicalLevel; case .commercial: cur = c.commercialLevel }
        if kind != .stadium && cur >= 20 { return "Already at maximum level." }
        let u = upgradeCost(kind, current: cur, capacity: c.capacity)
        if c.balance < u.cost { return "Insufficient funds (\(Fmt.money(u.cost)) needed)." }
        post(&w, clubId, .construction, u.cost, "\(kind.rawValue) project")
        let pid = w.nextProjectId; w.nextProjectId += 1
        w.clubs[clubId]!.projects.append(ClubProject(id: pid, kind: kind, cost: u.cost, start: w.date, end: w.date.adding(days: u.days), newLevel: u.newLevel))
        return nil
    }

    static func completeProject(_ w: inout World, _ id: Int, _ p: ClubProject) {
        var c = w.club(id)
        switch p.kind {
        case .stadium: c.capacity = p.newLevel
        case .training: c.trainingLevel = p.newLevel
        case .youth: c.youthLevel = p.newLevel
        case .scouting: c.scoutingLevel = p.newLevel
        case .medical: c.medicalLevel = p.newLevel
        case .commercial: c.commercialLevel = p.newLevel
        }
        c.projects.removeAll { $0.id == p.id }
        w.clubs[id] = c
        if id == w.userClubId { Inbox.send(&w, .general, "Club Secretary", "\(p.kind.rawValue) completed", "The \(p.kind.rawValue.lowercased()) project has been completed.") }
    }
}

enum SponsorEngine {
    static func index(_ w: World, _ c: Club) -> Double {
        let r = pow(Double(c.reputation) / 100, 1.8)
        let div = c.topTier ? 1.0 : 0.38
        let pos = Double(c.lastSeasonPosition > 0 ? c.lastSeasonPosition : w.clubsPerDivision)
        let posF = 1.1 - 0.25 * pos / Double(w.clubsPerDivision)
        let form = 0.9 + 0.2 * c.fanSatisfaction / 100
        let fans = 0.9 + min(0.3, log10(Double(max(c.fanbase, 1000))) / 25)
        let honours = 1 + min(0.2, Double(c.titles) * 0.01)
        return r * div * posF * form * fans * honours * (1 + Double(c.commercialLevel) / 40)
    }

    static func fairValue(_ w: World, _ c: Club, _ slot: SponsorSlot) -> Int {
        Int((250_000 + index(w, c) * 12_000_000) * slot.weight / 10_000) * 10_000
    }

    static func makeOffer(_ w: inout World, clubId: Int, slot: SponsorSlot, renewal: Bool = false, around: SponsorDeal? = nil) -> SponsorOffer {
        let c = w.club(clubId)
        let fair = Double(fairValue(w, c, slot))
        let ask = Int(fair * w.rng.range(0.78, 1.05) / 10_000) * 10_000
        let maxA = Int(Double(ask) * w.rng.range(1.06, 1.28) / 10_000) * 10_000
        let years = w.rng.int(1...4)
        let brands = WorldData.sponsorBrands[slot] ?? ["Generic Co"]
        let taken = Set(w.deals.filter { $0.clubId == clubId }.map { $0.sponsor })
        var brand = around?.sponsor ?? w.rng.pick(brands)
        if !renewal { var tries = 0; while taken.contains(brand) && tries < 10 { brand = w.rng.pick(brands); tries += 1 } }
        var bonuses: [SponsorBonus] = []
        let b = max(20_000, ask / 12)
        if c.topTier { bonuses.append(SponsorBonus(kind: .topThree, amount: b * 2)); bonuses.append(SponsorBonus(kind: .titleWin, amount: b * 4)) }
        else { bonuses.append(SponsorBonus(kind: .promotion, amount: b * 3)) }
        bonuses.append(SponsorBonus(kind: .survival, amount: b)); bonuses.append(SponsorBonus(kind: .perWin, amount: max(5_000, b / 20)))
        var conds: [String] = ["Club must wear sponsor branding on all matchdays."]
        if slot == .stadium { conds.append("Stadium renamed for the duration of the deal.") }
        if w.rng.chance(0.4) { conds.append("Sponsor may terminate if the club is relegated.") }
        let id = w.nextDealId; w.nextDealId += 1
        return SponsorOffer(id: id, clubId: clubId, slot: slot, sponsor: brand, annual: ask, years: years, signingBonus: ask / 10, bonuses: bonuses, conditions: conds,
                            expires: w.date.adding(days: 45), maxAnnual: maxA, preferredYears: years, isRenewal: renewal, note: renewal ? "Renewal offer from your current partner." : "")
    }

    static func sign(_ w: inout World, _ o: SponsorOffer, years: Int? = nil, annual: Int? = nil, rename: Bool = false) {
        let y = years ?? o.years
        let id = w.nextDealId; w.nextDealId += 1
        let deal = SponsorDeal(id: id, clubId: o.clubId, slot: o.slot, sponsor: o.sponsor, annual: annual ?? o.annual, start: w.date, end: w.date.adding(days: y * 365),
                               signingBonus: o.signingBonus, bonuses: o.bonuses, conditions: o.conditions)
        w.deals.append(deal)
        Fin.post(&w, o.clubId, .sponsorship, o.signingBonus, "Signing bonus – \(o.sponsor)")
        // Only a naming-rights deal the manager signs renames the ground; it gets its own name back when the deal ends.
        if rename && o.slot == .stadium && o.clubId >= 0, var c = w.clubs[o.clubId] {
            if c.homeGround == nil { c.homeGround = c.stadiumName }
            c.stadiumName = o.sponsor + " Stadium"
            w.clubs[o.clubId] = c
        }
    }

    static func seedAllDeals(_ w: inout World) {
        for c in w.clubs.all {
            for slot in SponsorSlot.allCases {
                for _ in 0..<(slot == .secondary ? 2 : 1) {
                    var o = makeOffer(&w, clubId: c.id, slot: slot)
                    o.annual = Int(Double(o.annual) * 0.97)
                    sign(&w, o)
                    // randomise remaining term
                    w.deals[w.deals.count - 1].end = w.date.adding(days: w.rng.int(120...(o.years * 365 + 200)))
                    w.clubs[c.id]!.balance -= o.signingBonus  // initial deals' bonus shouldn't inflate balances
                    w.books[c.id] = FinanceBook()
                }
            }
        }
    }

    enum Result { case accepted, counter(Int, Int), walkedAway }

    static func negotiate(_ w: inout World, offerId: Int, annual: Int, years: Int) -> Result {
        guard let i = w.sponsorOffers.firstIndex(where: { $0.id == offerId }) else { return .walkedAway }
        var o = w.sponsorOffers[i]
        let fd = 1 + Double(w.bestStaff(o.clubId, .finance)) * 0.004
        let eff = Double(o.maxAnnual) * (1 - 0.02 * Double(abs(years - o.preferredYears))) * fd
        if Double(annual) <= eff || annual <= o.annual {
            sign(&w, o, years: years, annual: annual)
            w.sponsorOffers.removeAll { $0.id == offerId }
            return .accepted
        }
        o.round += 1
        if o.round >= 3 { w.sponsorOffers.remove(at: i); return .walkedAway }
        let counter = Int((Double(o.annual) + eff) / 2 / 10_000) * 10_000
        o.annual = max(o.annual, counter); o.years = years
        w.sponsorOffers[i] = o
        return .counter(o.annual, years)
    }

    static func accept(_ w: inout World, offerId: Int) {
        guard let o = w.sponsorOffers.first(where: { $0.id == offerId }) else { return }
        // replace existing deal in single-slot categories
        if o.slot != .secondary { w.deals.removeAll { $0.clubId == o.clubId && $0.slot == o.slot } }
        sign(&w, o, rename: true)
        w.sponsorOffers.removeAll { $0.id == offerId }
        Inbox.resolve(&w, action: .sponsorOffer(offerId))
    }

    /// Monthly sponsorship housekeeping for all clubs.
    static func monthly(_ w: inout World) {
        w.sponsorOffers.removeAll { $0.expires < w.date }
        for c in w.clubs.all {
            let own = w.deals.filter { $0.clubId == c.id }
            for slot in SponsorSlot.allCases {
                let have = own.filter { $0.slot == slot }
                let needs = have.count < slot.maxCount || have.contains { $0.end.day - w.date.day < 90 }
                guard needs else { continue }
                if c.id == w.userClubId {
                    let pending = w.sponsorOffers.filter { $0.clubId == c.id && $0.slot == slot }
                    if pending.isEmpty && w.rng.chance(0.7) {
                        let expiring = have.first { $0.end.day - w.date.day < 90 }
                        let o = makeOffer(&w, clubId: c.id, slot: slot, renewal: expiring != nil, around: expiring)
                        w.sponsorOffers.append(o)
                        Inbox.send(&w, .sponsor, o.sponsor, "\(o.isRenewal ? "Renewal" : "Sponsorship") offer: \(slot.rawValue)", "\(o.sponsor) would like to partner with \(c.name) as \(slot.rawValue.lowercased()) for \(o.years) year(s) at \(Fmt.money(o.annual)) per year plus a \(Fmt.money(o.signingBonus)) signing bonus. The offer is open until \(Fmt.date(o.expires)).", action: .sponsorOffer(o.id), urgent: false)
                        if w.sponsorOffers.count > 14 { w.sponsorOffers.removeFirst() }
                    }
                } else {
                    // AI picks best of two offers
                    var best = makeOffer(&w, clubId: c.id, slot: slot)
                    let alt = makeOffer(&w, clubId: c.id, slot: slot)
                    if alt.annual > best.annual { best = alt }
                    if have.count >= slot.maxCount, let old = have.min(by: { $0.end < $1.end }) { w.deals.removeAll { $0.id == old.id } }
                    sign(&w, best)
                    w.clubs[c.id]!.balance -= 0
                }
            }
        }
        // expired deals leave
        w.deals.removeAll { $0.end < w.date && $0.clubId != w.userClubId }
        let expired = w.deals.filter { $0.end < w.date && $0.clubId == w.userClubId }
        for d in expired { Inbox.send(&w, .sponsor, d.sponsor, "Contract expired", "Your \(d.slot.rawValue.lowercased()) agreement with \(d.sponsor) has expired.") }
        w.deals.removeAll { $0.end < w.date }
        restoreGrounds(&w)
    }

    /// Gives a club its ground's own name back once no naming-rights deal is running.
    static func restoreGrounds(_ w: inout World) {
        for c in w.clubs.all where c.homeGround != nil {
            if !w.deals.contains(where: { $0.clubId == c.id && $0.slot == .stadium && c.stadiumName.hasPrefix($0.sponsor) }) {
                w.clubs[c.id]!.stadiumName = c.homeGround!; w.clubs[c.id]!.homeGround = nil
            }
        }
    }

    static func seasonEndBonuses(_ w: inout World, pos: [Int: Int], promoted: Set<Int>, relegatedSet: Set<Int>, wins: [Int: Int], points: [Int: Int]) {
        for d in w.deals {
            let p = pos[d.clubId] ?? 99
            var total = 0
            let div = w.club(d.clubId).division
            for b in d.bonuses {
                switch b.kind {
                case .titleWin: if p == 1 && div == 1 { total += b.amount }
                case .topThree: if p <= 3 && div == 1 { total += b.amount }
                case .promotion: if promoted.contains(d.clubId) { total += b.amount }
                case .survival: if !relegatedSet.contains(d.clubId) { total += b.amount }
                case .perWin: total += b.amount * (wins[d.clubId] ?? 0)
                case .cleanSweep: if (points[d.clubId] ?? 0) >= 60 { total += b.amount }
                }
            }
            if total > 0 { Fin.post(&w, d.clubId, .sponsorship, total, "Performance bonuses – \(d.sponsor)") }
            if d.conditions.contains(where: { $0.contains("relegated") }) && relegatedSet.contains(d.clubId) {
                w.deals.removeAll { $0.id == d.id }
                if d.clubId == w.userClubId { Inbox.send(&w, .sponsor, d.sponsor, "Sponsor terminates after relegation", "\(d.sponsor) have exercised their relegation clause and terminated the agreement.") }
            }
        }
    }
}
