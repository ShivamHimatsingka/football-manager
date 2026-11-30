import Foundation

enum TermsResult { case accepted, counter(Int), refused(String) }

enum TransferEngine {
    static func seasonEnd(_ w: World) -> GameDate { GameDate(w.date.month >= 7 ? w.date.year + 1 : w.date.year, 6, 30) }

    static func askingPrice(_ w: World, _ p: Player, buyer: Int) -> Int {
        var m = 1.12
        if p.transferListed { m -= 0.15 }
        if p.role == .keyPlayer { m += 0.2 }
        if p.contractEnd <= (w.date.month >= 7 ? w.date.year + 1 : w.date.year) { m -= 0.15 }
        if let s = w.clubs[p.clubId], let b = w.clubs[buyer], s.reputation > b.reputation + 15 { m += 0.1 }
        if let s = w.clubs[p.clubId], s.style == .dealer { m += 0.05 }
        return Int(Double(p.value) * m)
    }

    // MARK: user bids

    static func submitBid(_ w: inout World, buyer: Int, playerId: Int, kind: DealKind, fee: Int, instalments: Int = 1, bonus: Int = 0, exchange: Int = -1, wageShare: Int = 100) -> String? {
        guard let p = w.players[playerId] else { return "Player not found." }
        if p.clubId == buyer { return "That player is already at your club." }
        if p.clubId < 0 { return "Free agents are signed directly via contract talks." }
        if !w.transferWindowOpen { return "The transfer window is closed." }
        if w.transferOffers.contains(where: { $0.playerId == playerId && $0.buyer == buyer && ($0.status == .pending || $0.status == .countered || $0.status == .accepted) }) { return "You already have an active offer for this player." }
        let c = w.club(buyer)
        var cost = fee / max(1, instalments)
        if kind == .loan { cost = fee }
        if cost + bonus > c.transferBudget && !(kind == .transfer && exchange >= 0 && cost <= c.transferBudget) { return "This exceeds your available transfer budget (\(Fmt.money(c.transferBudget)))." }
        let oid = w.newOfferId()
        let off = TransferOffer(id: oid, playerId: playerId, buyer: buyer, seller: p.clubId, kind: kind, fee: fee, instalments: instalments, appearanceBonus: bonus,
                                exchangePlayerId: exchange, loanEnd: kind == .loan ? seasonEnd(w) : nil, wageShare: wageShare, created: w.date, respondBy: w.date.adding(days: w.rng.int(1...3)))
        w.transferOffers.append(off)
        return nil
    }

    static func withdraw(_ w: inout World, offerId: Int) {
        if let i = w.transferOffers.firstIndex(where: { $0.id == offerId }) { w.transferOffers[i].status = .withdrawn }
    }

    /// Daily: AI clubs respond to the user's bids.
    static func processUserBids(_ w: inout World) {
        for i in w.transferOffers.indices {
            var o = w.transferOffers[i]
            guard o.buyer == w.userClubId, o.status == .pending, o.respondBy <= w.date, !o.fromAI else { continue }
            guard let p = w.players[o.playerId], p.clubId == o.seller else { o.status = .expired; w.transferOffers[i] = o; continue }
            if !w.transferWindowOpen { o.status = .expired; w.transferOffers[i] = o; continue }
            let ask = askingPrice(w, p, buyer: o.buyer)
            var offered = Double(o.fee) * (1 - 0.03 * Double(max(0, o.instalments - 1))) + Double(o.appearanceBonus) * 0.5
            if o.exchangePlayerId >= 0, let ex = w.players[o.exchangePlayerId] { offered += Double(ex.value) * 0.8 }
            let seller = w.club(o.seller)
            var reply = ""
            if o.kind == .loan {
                let squadN = w.squad(of: o.seller).count
                let ok = squadN > 21 && (p.role != .keyPlayer || p.loanListed) && Double(o.fee) >= Double(p.wage) * 8
                if ok { o.status = .accepted; reply = "\(seller.name) have agreed to loan \(p.name) until \(Fmt.date(o.loanEnd ?? seasonEnd(w)))." }
                else { o.status = .rejected; reply = "\(seller.name) rejected your loan request for \(p.name)." }
            } else if offered >= Double(ask) {
                o.status = .accepted; reply = "\(seller.name) have accepted your bid of \(Fmt.money(o.fee)) for \(p.name). You may now negotiate personal terms."
            } else if offered >= Double(ask) * 0.82 && o.counterFee == 0 {
                o.status = .countered; o.counterFee = Int(Double(ask) * w.rng.range(1.0, 1.06) / 1000) * 1000
                reply = "\(seller.name) have rejected your bid but would accept \(Fmt.money(o.counterFee)) for \(p.name)."
            } else {
                o.status = .rejected; reply = "\(seller.name) have rejected your bid for \(p.name) outright."
            }
            w.transferOffers[i] = o
            let act: MessageAction = o.status == .accepted ? .playerTerms(o.id) : (o.status == .countered ? .counterOffer(o.id) : .none)
            Inbox.send(&w, .transfer, seller.name, "Bid response: \(p.name)", reply, action: act, urgent: o.status != .rejected)
        }
    }

    static func acceptCounter(_ w: inout World, offerId: Int) -> String? {
        guard let i = w.transferOffers.firstIndex(where: { $0.id == offerId }) else { return "Offer not found." }
        let o = w.transferOffers[i]
        let c = w.club(o.buyer)
        if o.counterFee / max(1, o.instalments) > c.transferBudget { return "You can't afford \(Fmt.money(o.counterFee)) with your current transfer budget." }
        w.transferOffers[i].fee = o.counterFee
        w.transferOffers[i].status = .accepted
        Inbox.resolve(&w, action: .counterOffer(offerId))
        return nil
    }

    static func playerTerms(_ w: World, _ o: TransferOffer, wage: Int, years: Int, signing: Int) -> TermsResult {
        guard let p = w.players[o.playerId] else { return .refused("Player unavailable.") }
        let buyer = w.club(o.buyer)
        let demand = Economy.demandedWage(p, club: buyer, date: w.date)
        if p.personality == .ambitious && buyer.reputation < p.overall - 20 { return .refused("\(p.name) wants to play for a bigger club.") }
        if p.age(on: w.date) >= 30 && years > 3 { return .counter(Int(Double(demand) * 1.0)) }
        let eff = Double(wage) + Double(signing) / Double(max(years, 1) * 52) * 0.8
        if eff >= Double(demand) * 0.97 { return .accepted }
        if eff >= Double(demand) * 0.75 { return .counter(demand) }
        return .refused("\(p.name) feels the offer is far too low.")
    }

    /// Finish a deal after personal terms are agreed.
    static func completeUserDeal(_ w: inout World, offerId: Int, wage: Int, years: Int, signing: Int) -> String? {
        guard let i = w.transferOffers.firstIndex(where: { $0.id == offerId }) else { return "Offer not found." }
        var o = w.transferOffers[i]
        let c = w.club(o.buyer)
        if wage * 52 / 52 + w.wageBill(o.buyer) > c.wageBudget + c.wageBudget / 10 && o.kind == .transfer { return "This would breach your wage budget (\(Fmt.money(c.wageBudget))/week)." }
        if !w.transferWindowOpen { return "The window has closed." }
        o.agreedWage = wage; o.agreedYears = years; o.signingBonus = signing
        w.transferOffers[i] = o
        executeTransfer(&w, offerIndex: i)
        Inbox.resolve(&w, action: .playerTerms(offerId))
        return nil
    }

    static func executeTransfer(_ w: inout World, offerIndex i: Int) {
        var o = w.transferOffers[i]
        guard var p = w.players[o.playerId] else { return }
        let seller = o.seller, buyer = o.buyer
        let fromName = w.clubName(seller), toName = w.clubName(buyer)
        let first = o.kind == .loan ? o.fee : o.fee / max(1, o.instalments)
        Fin.post(&w, buyer, o.kind == .loan ? .loanFees : .transferFees, first, "\(p.name) from \(fromName)")
        Fin.post(&w, seller, o.kind == .loan ? .loanIncome : .transferIncome, first, "\(p.name) to \(toName)")
        w.clubs[buyer]!.transferBudget = max(0, w.club(buyer).transferBudget - (o.kind == .loan ? o.fee : o.fee))
        if o.kind == .transfer {
            w.clubs[seller]!.transferBudget += o.fee * 6 / 10
            for k in 1..<max(1, o.instalments) {
                let id = w.nextInstalmentId; w.nextInstalmentId += 1
                w.instalments.append(Instalment(id: id, date: w.date.adding(days: 365 * k), from: buyer, to: seller, amount: o.fee / o.instalments, text: "Instalment for \(p.name)"))
            }
        }
        if o.signingBonus > 0 { Fin.post(&w, buyer, .bonuses, o.signingBonus, "Signing bonus – \(p.name)") }
        // exchange player moves the other way
        if o.exchangePlayerId >= 0, var ex = w.players[o.exchangePlayerId] {
            ex.clubId = seller; ex.joinedClub = w.date; ex.transferListed = false
            w.players[ex.id] = ex
            Development.removeFromLineups(&w, buyer, ex.id)
        }
        if seller == w.userClubId { Decisions.departure(&w, player: p, club: seller, sold: true) }
        Development.removeFromLineups(&w, seller, p.id)
        p.clubId = buyer
        p.joinedClub = w.date
        p.transferListed = false; p.loanListed = false
        p.morale = 80
        if o.kind == .loan { p.parentClubId = seller; p.loanEnd = o.loanEnd ?? seasonEnd(w) }
        else {
            p.parentClubId = nil
            p.contractEnd = (w.date.month >= 7 ? w.date.year + 1 : w.date.year) + max(1, o.agreedYears == 0 ? 3 : o.agreedYears) - 1
            if o.agreedWage > 0 { p.wage = o.agreedWage }
            if o.appearanceBonus > 0 { p.bonusAppsLeft = 20; p.bonusAmount = o.appearanceBonus; p.bonusToClub = seller }
        }
        let squadBest = w.squad(of: buyer).filter { $0.position == p.position }.map { $0.overall }.sorted(by: >)
        p.role = p.overall >= (squadBest.first ?? 0) ? .keyPlayer : (p.overall >= (squadBest.dropFirst().first ?? 0) ? .firstTeam : .rotation)
        p.level = .first
        w.players[p.id] = p
        PlayerFactory.assignShirtNumbers(world: &w, clubId: buyer)
        w.clubs[buyer]!.chemistry = max(20, w.club(buyer).chemistry - 3)
        o.status = .completed
        w.transferOffers[i] = o
        let rid = w.transfers.count + 1
        w.transfers.append(TransferRecord(id: rid, date: w.date, season: w.season, playerId: p.id, playerName: p.name, from: seller, to: buyer, fromName: fromName, toName: toName, fee: o.fee, kind: o.kind, overall: p.overall))
        if w.transfers.count > 800 { w.transfers.removeFirst(100) }
        if o.kind == .transfer {
            w.records.consider(key: "fee", title: "Record transfer fee", value: o.fee, text: "\(p.name): \(fromName) → \(toName)", season: w.season)
            if o.fee >= 2_000_000 || buyer == w.userClubId || seller == w.userClubId {
                News.post(&w, .transfer, "\(toName) sign \(p.name) from \(fromName) for \(Fmt.money(o.fee))", "\(p.name) (\(p.age(on: w.date)), \(p.position.rawValue), \(p.overall)) completes a move to \(toName).", [buyer, seller], importance: o.fee > 10_000_000 ? 3 : 2)
            }
        } else {
            News.post(&w, .transfer, "\(toName) borrow \(p.name) from \(fromName)", "\(p.name) joins on loan until \(Fmt.date(o.loanEnd ?? w.date)).", [buyer, seller])
        }
        if buyer == w.userClubId || seller == w.userClubId {
            Inbox.send(&w, .transfer, "Club Secretary", "Deal completed: \(p.name)", "\(p.name) has \(buyer == w.userClubId ? "joined" : "left") the club (\(o.kind.rawValue.lowercased()), \(Fmt.money(o.fee))).", action: .player(p.id))
        }
        for k in w.transferOffers.indices where w.transferOffers[k].playerId == o.playerId && w.transferOffers[k].id != o.id && [.pending, .countered, .accepted].contains(w.transferOffers[k].status) { w.transferOffers[k].status = .expired }
    }

    // MARK: free agents & contracts

    static func signFreeAgent(_ w: inout World, clubId: Int, playerId: Int, wage: Int, years: Int, signing: Int) -> String? {
        guard var p = w.players[playerId], p.clubId == -1 else { return "Player is not a free agent." }
        let c = w.club(clubId)
        if w.wageBill(clubId) + wage > c.wageBudget + c.wageBudget / 10 && clubId == w.userClubId { return "This would breach your wage budget." }
        if signing > c.transferBudget && clubId == w.userClubId { return "Signing bonus exceeds your transfer budget." }
        p.clubId = clubId; p.joinedClub = w.date; p.wage = wage
        p.contractEnd = (w.date.month >= 7 ? w.date.year + 1 : w.date.year) + max(1, years) - 1
        p.level = .first; p.role = .rotation; p.morale = 75
        w.players[playerId] = p
        if signing > 0 { Fin.post(&w, clubId, .bonuses, signing, "Signing bonus – \(p.name)"); w.clubs[clubId]!.transferBudget = max(0, w.club(clubId).transferBudget - signing) }
        PlayerFactory.assignShirtNumbers(world: &w, clubId: clubId)
        if clubId == w.userClubId { News.post(&w, .transfer, "\(c.name) sign free agent \(p.name)", "\(p.name) joins on a free transfer.", [clubId]) }
        return nil
    }

    static func renewalTerms(_ w: World, playerId: Int, wage: Int, years: Int, bonus: Int) -> TermsResult {
        guard let p = w.players[playerId] else { return .refused("Unavailable") }
        let demand = Int(Double(Economy.demandedWage(p, club: w.clubs[p.clubId], date: w.date)) * (p.unhappy ? 1.1 : 1.0))
        let eff = Double(wage) + Double(bonus) / Double(max(years, 1) * 52) * 0.8
        if p.personality == .ambitious && w.club(p.clubId).reputation < p.overall - 22 { return .refused("\(p.name) wants a bigger club and won't commit.") }
        if eff >= Double(demand) * 0.95 { return .accepted }
        if eff >= Double(demand) * 0.7 { return .counter(demand) }
        return .refused("\(p.name) rejected your offer outright.")
    }

    static func applyRenewal(_ w: inout World, playerId: Int, wage: Int, years: Int, bonus: Int) {
        guard var p = w.players[playerId] else { return }
        p.wage = wage
        p.contractEnd = (w.date.month >= 7 ? w.date.year + 1 : w.date.year) + max(1, years) - 1
        p.wantsNewContract = false; p.unhappy = false; p.morale = min(100, p.morale + 8)
        w.players[playerId] = p
        if bonus > 0 { Fin.post(&w, p.clubId, .bonuses, bonus, "Contract bonus – \(p.name)") }
        Inbox.resolve(&w, action: .renewContract(playerId))
    }

    // MARK: AI incoming offers for the user's players

    static func generateOffersForUser(_ w: inout World) {
        guard w.transferWindowOpen, w.rng.chance(0.08) else { return }
        let uid = w.userClubId
        let squad = w.squad(of: uid).filter { $0.level != .youth && $0.parentClubId == nil }
        guard !squad.isEmpty else { return }
        let cands = squad.filter { p in !w.transferOffers.contains { $0.playerId == p.id && $0.fromAI && $0.status == .pending } }
        guard !cands.isEmpty else { return }
        let weights = cands.map { Double($0.overall) * ($0.transferListed ? 4 : 1) * ($0.value > 500_000 ? 1 : 0.4) }
        let p = cands[w.rng.weighted(weights)]
        let bidders = w.clubs.all.filter { $0.id != uid && $0.transferBudget > Int(Double(p.value) * 0.7) && $0.reputation >= w.club(uid).reputation - 25 }
        guard let b = bidders.randomElement() else { return }
        let fee = Int(Double(p.value) * w.rng.range(0.8, 1.2) / 1000) * 1000
        let oid = w.newOfferId()
        w.transferOffers.append(TransferOffer(id: oid, playerId: p.id, buyer: b.id, seller: uid, kind: .transfer, fee: fee, status: .pending, created: w.date, respondBy: w.date.adding(days: 7), fromAI: true))
        Inbox.send(&w, .transfer, b.name, "Offer for \(p.name)", "\(b.name) have made a bid of \(Fmt.money(fee)) for \(p.name) (value \(Fmt.money(p.value))). You can accept, reject or counter.", action: .transferOffer(oid), urgent: true)
    }

    enum UserReply { case accept, reject, counter(Int) }

    static func respondToAIOffer(_ w: inout World, offerId: Int, reply: UserReply) -> String {
        guard let i = w.transferOffers.firstIndex(where: { $0.id == offerId }), w.transferOffers[i].fromAI, let p = w.players[w.transferOffers[i].playerId] else { return "Offer no longer valid." }
        var o = w.transferOffers[i]
        Inbox.resolve(&w, action: .transferOffer(offerId))
        switch reply {
        case .reject: o.status = .rejected; w.transferOffers[i] = o; return "Offer rejected."
        case .accept:
            guard w.transferWindowOpen else { o.status = .expired; w.transferOffers[i] = o; return "The window has closed." }
            o.agreedYears = 4; o.agreedWage = Int(Double(p.wage) * 1.2)
            w.transferOffers[i] = o
            executeTransfer(&w, offerIndex: i)
            return "\(p.name) has been sold for \(Fmt.money(o.fee))."
        case .counter(let fee):
            let b = w.club(o.buyer)
            if Double(fee) <= Double(p.value) * 1.25 && fee <= b.transferBudget {
                o.fee = fee; w.transferOffers[i] = o
                guard w.transferWindowOpen else { return "The window has closed." }
                o.agreedYears = 4; o.agreedWage = Int(Double(p.wage) * 1.2); w.transferOffers[i] = o
                executeTransfer(&w, offerIndex: i)
                return "\(b.name) accepted your counter. \(p.name) has been sold for \(Fmt.money(fee))."
            }
            o.status = .rejected; w.transferOffers[i] = o
            return "\(b.name) refused to meet your asking price and withdrew."
        }
    }

    // MARK: AI market activity

    static func aiDaily(_ w: inout World) {
        let windowOpen = w.transferWindowOpen
        // free agents
        if w.rng.chance(0.25) { signFreeAgentsAI(&w) }
        guard windowOpen else { expireOffers(&w); return }
        let deadlineBoost = (w.date.month == 8 && w.date.dayOfMonth >= 25) || (w.date.month == 1 && w.date.dayOfMonth >= 25) ? 2.0 : 1.0
        for c in w.clubs.all where c.id != w.userClubId {
            let rate = (c.style == .dealer ? 0.10 : (c.style == .bigSpender ? 0.08 : 0.05)) * deadlineBoost * w.difficulty.aiSharpness
            guard w.rng.chance(rate) else { continue }
            aiBuy(&w, c.id)
        }
        // loans for user's loan-listed players
        if w.rng.chance(0.05) {
            let listed = w.squad(of: w.userClubId).filter { $0.loanListed && $0.parentClubId == nil }
            if let p = listed.randomElement(), let b = w.clubs.all.filter({ $0.id != w.userClubId && w.squad(of: $0.id).count < 30 }).randomElement() {
                let oid = w.newOfferId()
                var o = TransferOffer(id: oid, playerId: p.id, buyer: b.id, seller: w.userClubId, kind: .loan, fee: p.wage * 10, status: .accepted, created: w.date, respondBy: w.date, fromAI: true)
                o.loanEnd = seasonEnd(w)
                w.transferOffers.append(o)
                executeTransfer(&w, offerIndex: w.transferOffers.count - 1)
                Inbox.send(&w, .transfer, b.name, "Loan completed: \(p.name)", "\(b.name) have taken \(p.name) on loan until the end of the season, paying \(Fmt.money(o.fee)).", action: .player(p.id))
            }
        }
        expireOffers(&w)
    }

    static func expireOffers(_ w: inout World) {
        for i in w.transferOffers.indices where [.pending, .countered].contains(w.transferOffers[i].status) && w.transferOffers[i].respondBy.adding(days: 14) < w.date { w.transferOffers[i].status = .expired }
        if w.transferOffers.count > 150 { w.transferOffers.removeAll { [.completed, .expired, .rejected, .withdrawn].contains($0.status) && $0.created.adding(days: 120) < w.date } }
    }

    static func aiBuy(_ w: inout World, _ cid: Int) {
        let c = w.club(cid)
        let squad = w.squad(of: cid)
        // find weakest starting slot
        var worstSlot = -1, worstGap = 999.0
        for (i, s) in c.tactics.slots.enumerated() where i < c.lineup.count {
            guard let p = w.players[c.lineup[i]] else { continue }
            let r = p.rating(at: s.pos)
            if r < worstGap { worstGap = r; worstSlot = i }
        }
        let pos = worstSlot >= 0 ? c.tactics.slots[worstSlot].pos : .CM
        let squadBig = squad.count >= 34
        let budget = c.transferBudget
        guard budget > 100_000 || squad.count < 22 else { return }
        let wageRoom = c.wageBudget - w.wageBill(cid)
        let youthBias = c.style == .youthDeveloper
        var best: Player?, bestScore = 0.0
        for p in w.players.dict.values where p.clubId != cid && p.clubId != w.userClubId && !p.retired && p.level != .youth && p.parentClubId == nil && p.clubId >= 0 {
            let fit = p.rating(at: pos)
            guard fit > worstGap + 2.5 else { continue }
            let age = p.age(on: w.date)
            if youthBias && age > 25 { continue }
            let price = askingPrice(w, p, buyer: cid)
            guard price <= budget, p.wage <= max(wageRoom, p.wage / 2 * (squadBig ? 0 : 1)) || wageRoom > p.wage else { continue }
            if let s = w.clubs[p.clubId], s.reputation > c.reputation + 25 && !p.transferListed { continue }
            if p.role == .keyPlayer && !p.transferListed && w.rng.chance(0.7) { continue }
            var sc = fit - worstGap - Double(price) / Double(max(budget, 1)) * 3
            if youthBias { sc += Double(p.potential - p.overall) * 0.2 }
            if sc > bestScore { bestScore = sc; best = p }
        }
        guard let p = best else { return }
        let price = askingPrice(w, p, buyer: cid)
        var o = TransferOffer(id: w.newOfferId(), playerId: p.id, buyer: cid, seller: p.clubId, kind: .transfer, fee: price, status: .accepted, created: w.date, respondBy: w.date)
        o.agreedYears = w.rng.int(2...4); o.agreedWage = Economy.demandedWage(p, club: c, date: w.date)
        w.transferOffers.append(o)
        let idx = w.transferOffers.count - 1
        // seller gets a replacement through its own market actions later
        executeTransfer(&w, offerIndex: idx)
        // AI squads re-pick
        AIManager.autoPickLineup(&w, clubId: cid)
        AIManager.autoPickLineup(&w, clubId: o.seller)
    }

    static func signFreeAgentsAI(_ w: inout World) {
        let free = w.players.dict.values.filter { $0.clubId == -1 && !$0.retired }.sorted { $0.overall > $1.overall }
        guard !free.isEmpty else { return }
        for c in w.clubs.all where c.id != w.userClubId {
            let squad = w.squad(of: c.id)
            let need = squad.count < 24
            guard need || w.rng.chance(0.03) else { continue }
            let weakest = squad.filter { $0.level == .first }.suffix(8).map { $0.overall }.min() ?? 40
            let counts = Dictionary(grouping: squad, by: { $0.position.line }).mapValues { $0.count }
            let wantLine: Line? = (counts[.gk] ?? 0) < 2 ? .gk : ((counts[.def] ?? 0) < 7 ? .def : ((counts[.mid] ?? 0) < 7 ? .mid : ((counts[.att] ?? 0) < 4 ? .att : nil)))
            if let p = free.first(where: { ($0.overall > weakest || need) && (wantLine == nil || $0.position.line == wantLine!) && $0.wage < max(500, c.wageBudget - w.wageBill(c.id)) && w.players[$0.id]!.clubId == -1 }) {
                _ = signFreeAgent(&w, clubId: c.id, playerId: p.id, wage: Economy.demandedWage(p, club: c, date: w.date), years: w.rng.int(1...3), signing: 0)
                w.players[p.id]!.contractEnd = w.season + w.rng.int(1...3)
            }
        }
    }

    /// Spring contract renewals for AI clubs.
    static func aiRenewals(_ w: inout World) {
        for p in w.players.dict.values where p.clubId >= 0 && p.clubId != w.userClubId && p.contractEnd <= w.season + 1 && !p.retired {
            if p.parentClubId != nil { continue }
            let age = p.age(on: w.date)
            let keep = p.overall >= 55 || p.potential >= 65 || p.level == .youth
            if keep && w.rng.chance(age > 33 ? 0.4 : 0.8) {
                var q = p
                q.contractEnd = w.season + 1 + w.rng.int(1...4)
                q.wage = max(q.wage, Int(Double(Economy.demandedWage(q, club: w.clubs[q.clubId], date: w.date)) * 0.95))
                w.players[q.id] = q
            }
        }
    }

    static func expireContracts(_ w: inout World) {
        for p in w.players.dict.values where p.clubId >= 0 && !p.retired && p.parentClubId == nil && p.contractEnd <= w.season + 1 {
            let cid = p.clubId
            if cid == w.userClubId { Inbox.send(&w, .contract, "Club Secretary", "\(p.name) leaves on a free", "\(p.name)'s contract has expired and he has left the club.") }
            var q = p
            q.clubId = -1; q.transferListed = false; q.level = .first
            q.wage = Economy.demandedWage(q, club: nil, date: w.date)
            w.players[q.id] = q
            Development.removeFromLineups(&w, cid, p.id)
        }
        for s in w.staff.dict.values where s.clubId >= 0 && s.contractEnd <= w.season + 1 {
            if s.clubId == w.userClubId { Inbox.send(&w, .staff, "Club Secretary", "\(s.name) leaves", "\(s.name)'s (\(s.role.rawValue)) contract has expired.") ; w.staff[s.id]!.clubId = -1 }
            else if w.rng.chance(0.85) { w.staff[s.id]!.contractEnd = w.season + 1 + w.rng.int(1...3) }
            else { w.staff[s.id]!.clubId = -1 }
        }
    }

    /// AI clubs refill missing staff roles.
    static func refillStaff(_ w: inout World) {
        for c in w.clubs.all where c.id != w.userClubId {
            for role in StaffRole.allCases {
                if w.staffOf(c.id, role: role).count < role.standardCount {
                    if let s = w.staff.dict.values.filter({ $0.clubId == -1 && $0.role == role }).max(by: { $0.ability < $1.ability }) {
                        w.staff[s.id]!.clubId = c.id; w.staff[s.id]!.contractEnd = w.season + 1 + 2
                    } else { _ = PlayerFactory.makeStaff(world: &w, role: role, clubId: c.id, quality: 4 + Double(c.reputation) / 8) }
                }
            }
        }
        // keep a pool of free staff
        let free = w.staff.dict.values.filter { $0.clubId == -1 }.count
        if free < 20 { for _ in 0..<(25 - free) { _ = PlayerFactory.makeStaff(world: &w, role: w.rng.pick(StaffRole.allCases), clubId: -1, quality: w.rng.range(5, 15)) } }
        // keep a pool of free agents
        let freeP = w.players.dict.values.filter { $0.clubId == -1 && !$0.retired }.count
        if freeP < 40 {
            for _ in 0..<(50 - freeP) {
                var p = PlayerFactory.make(world: &w, position: w.rng.pick(PlayerFactory.squadTemplate), target: clamp(Int(w.rng.gauss(52, 7)), 38, 70), age: PlayerFactory.randomAge(&w.rng), clubId: -1, level: .first)
                p.wage = Economy.demandedWage(p, club: nil, date: w.date); w.players[p.id] = p
            }
        }
    }

    /// Keeps every AI squad playable (enough keepers and outfield cover) after retirements, sales and expiries.
    static func ensureBalance(_ w: inout World) {
        let need: [(Line, Int, [Position])] = [(.gk, 3, [.GK]), (.def, 8, [.CB, .CB, .RB, .LB]), (.mid, 8, [.CM, .CDM, .CAM, .CM]), (.att, 5, [.ST, .RW, .LW, .ST])]
        for c in w.clubs.all {
            let squad = w.squad(of: c.id).filter { $0.parentClubId == nil || $0.clubId == c.id }
            if c.id == w.userClubId {
                if squad.filter({ $0.position == .GK && $0.level != .youth }).count < 2 && w.rng.chance(0.5) {
                    Inbox.send(&w, .staff, w.bestStaffName(c.id, .assistant), "We need a goalkeeper", "Boss, we only have \(squad.filter { $0.position == .GK }.count) goalkeeper(s) available. Please sign another one.", urgent: true)
                }
                continue
            }
            for (line, minCount, positions) in need {
                var have = squad.filter { $0.position.line == line }.count
                var k = 0
                while have < minCount && k < 6 {
                    let pos = positions[k % positions.count]; k += 1
                    if let fa = w.players.dict.values.filter({ $0.clubId == -1 && !$0.retired && $0.position.line == line }).max(by: { $0.overall < $1.overall }) {
                        _ = signFreeAgent(&w, clubId: c.id, playerId: fa.id, wage: Economy.demandedWage(fa, club: c, date: w.date), years: w.rng.int(1...3), signing: 0)
                    } else {
                        var p = PlayerFactory.make(world: &w, position: pos, target: clamp(w.teamRating(c.id) - 8, 38, 70), age: w.rng.int(18...30), clubId: c.id, level: .reserve)
                        p.isReal = false; p.role = .backup
                        w.players[p.id] = p
                    }
                    have += 1
                }
            }
        }
    }

    static func processInstalments(_ w: inout World) {
        for ins in w.instalments where ins.date <= w.date {
            Fin.post(&w, ins.from, .transferFees, ins.amount, ins.text)
            Fin.post(&w, ins.to, .transferIncome, ins.amount, ins.text)
        }
        w.instalments.removeAll { $0.date <= w.date }
    }

    // MARK: staff

    static func hireStaff(_ w: inout World, staffId: Int, wage: Int, years: Int) -> String? {
        guard var s = w.staff[staffId], s.clubId == -1 else { return "Not available." }
        let uid = w.userClubId
        let existing = w.staffOf(uid, role: s.role).count
        if existing >= max(s.role.standardCount + 2, 3) { return "You already have enough \(s.role.rawValue.lowercased())s." }
        if Double(wage) < Double(s.wage) * 0.9 { return "\(s.name) wants at least \(Fmt.money(Int(Double(s.wage) * 0.9))) per week." }
        s.clubId = uid; s.wage = wage; s.contractEnd = (w.date.month >= 7 ? w.date.year + 1 : w.date.year) + years - 1
        w.staff[staffId] = s
        return nil
    }

    static func dismissStaff(_ w: inout World, staffId: Int) {
        guard var s = w.staff[staffId] else { return }
        let compensation = s.wage * 52 * max(1, s.contractEnd - w.date.year) / 3
        Fin.post(&w, s.clubId, .compensation, compensation, "Dismissed \(s.name)")
        s.clubId = -1
        w.staff[staffId] = s
    }
}

// MARK: - Scouting

enum ScoutingEngine {
    static func fuzz(_ value: Int, accuracy: Double, id: Int, salt: Int) -> Int {
        if accuracy >= 0.95 { return value }
        var h = UInt64(bitPattern: Int64(id &* 7919 &+ salt &* 104729))
        h = (h ^ (h >> 15)) &* 0x2545F4914F6CDD1D
        let r = Double(h % 1000) / 500.0 - 1.0
        return clamp(value + Int((r * (1 - accuracy) * 14).rounded()), 1, 99)
    }

    static func accuracy(_ w: World, _ playerId: Int) -> Double {
        guard let p = w.players[playerId] else { return 0 }
        if p.clubId == w.userClubId { return 1.0 }
        return w.scouting.knowledge[playerId] ?? clamp(0.1 + Double(w.club(w.userClubId).scoutingLevel) * 0.015, 0.1, 0.4)
    }

    static func weekly(_ w: inout World) {
        let uid = w.userClubId
        var found = 0
        for a in w.scouting.assignments {
            guard let s = w.staff[a.scoutId], s.clubId == uid else { continue }
            let acc = clamp(0.45 + Double(s.ability) * 0.025 + Double(w.club(uid).scoutingLevel) * 0.01, 0.4, 0.98)
            var pool = w.players.dict.values.filter { p in
                guard !p.retired, p.clubId != uid else { return false }
                let age = p.age(on: w.date)
                if age < a.minAge || age > a.maxAge { return false }
                if a.nationality != "Any" && p.nationality != a.nationality { return false }
                if let pos = a.position, p.position != pos { return false }
                if a.division == -1 && p.clubId != -1 { return false }
                if a.division > 0, w.clubs[p.clubId]?.division != a.division { return false }
                return true
            }
            pool.shuffle(using: &w.rng)
            for p in pool.prefix(Int(1 + Double(s.ability) / 7)) {
                w.scouting.knowledge[p.id] = max(w.scouting.knowledge[p.id] ?? 0, acc)
                let est = fuzz(p.overall, accuracy: acc, id: p.id, salt: 1)
                let pot = fuzz(p.potential, accuracy: acc, id: p.id, salt: 2)
                let attrs = p.position == .GK ? Attr.keeping : p.position.weights.map { $0.0 }
                let sorted = attrs.sorted { p.attrs[$0] > p.attrs[$1] }
                let rid = w.scouting.nextId; w.scouting.nextId += 1
                let squadAvg = w.squad(of: uid).filter { $0.position == p.position }.map { $0.overall }.max() ?? 50
                let rec = est > squadAvg + 3 ? "Recommended: would improve the first team." : (pot > squadAvg + 8 ? "Recommended: one for the future." : "Not an immediate priority.")
                w.scouting.reports.insert(ScoutReport(id: rid, date: w.date, playerId: p.id, scoutId: s.id, stars: clamp(Double(est - 38) / 10, 0.5, 5).rounded(), potentialStars: clamp(Double(pot - 38) / 10, 0.5, 5).rounded(),
                                                      summary: "\(p.name), \(p.age(on: w.date)), \(p.position.fullName) at \(w.clubName(p.clubId)). Estimated ability \(est), potential \(pot).",
                                                      strengths: sorted.prefix(2).map { $0.label }, weaknesses: sorted.suffix(2).map { $0.label }, recommendation: rec), at: 0)
                found += 1
            }
        }
        if w.scouting.reports.count > 200 { w.scouting.reports.removeLast(w.scouting.reports.count - 200) }
        if found > 0 { Inbox.send(&w, .scouting, "Scouting Department", "\(found) new scout report\(found == 1 ? "" : "s")", "Your scouts have filed \(found) new report(s). Open the Scouting screen to review them.") }
    }
}
