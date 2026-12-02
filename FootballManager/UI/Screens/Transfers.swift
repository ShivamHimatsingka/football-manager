import SwiftUI

struct MarketRow: Identifiable { let id: Int; let p: Player; let age: Int; let club: String; let ovr: Int; let pot: Int }

struct TransfersView: View {
    @EnvironmentObject var store: GameStore
    @State private var tab = 0
    @State private var search = ""
    @State private var posFilter: Position?
    @State private var lineFilter: Line?
    @State private var minAge = 15.0
    @State private var maxAge = 40.0
    @State private var nation = "Any"
    @State private var minOvr = 0.0
    @State private var maxValue = 200.0   // millions
    @State private var expiry = 0
    @State private var freeOnly = false
    @State private var selected: Int?
    @State private var sort = [KeyPathComparator(\MarketRow.ovr, order: .reverse)]
    @State private var termsOffer: Int?

    func rows(_ w: World) -> [MarketRow] {
        let uid = w.userClubId
        var out: [MarketRow] = []
        for p in w.players.dict.values where !p.retired && p.clubId != uid {
            if tab == 1 && p.clubId != -1 { continue }
            if tab == 0 && p.clubId == -1 && !freeOnly { }
            if tab == 3 && !w.scouting.shortlist.contains(p.id) { continue }
            if freeOnly && p.clubId != -1 { continue }
            let age = p.age(on: w.date)
            if Double(age) < minAge || Double(age) > maxAge { continue }
            if let pf = posFilter, p.position != pf { continue }
            if let lf = lineFilter, p.position.line != lf { continue }
            if nation != "Any" && p.nationality != nation { continue }
            if Double(p.value) > maxValue * 1_000_000 { continue }
            let acc = ScoutingEngine.accuracy(w, p.id)
            let ovr = ScoutingEngine.fuzz(p.overall, accuracy: acc, id: p.id, salt: 1)
            if Double(ovr) < minOvr { continue }
            if expiry == 1 && p.contractEnd > w.season + 1 { continue }
            if expiry == 2 && p.contractEnd > w.season + 2 { continue }
            if expiry == 1 && p.contractEnd < w.season + 1 { continue }
            if !search.isEmpty && !p.name.localizedCaseInsensitiveContains(search) { continue }
            if p.level == .youth && p.clubId >= 0 && age < 17 { }
            out.append(MarketRow(id: p.id, p: p, age: age, club: w.clubName(p.clubId), ovr: ovr, pot: ScoutingEngine.fuzz(p.potential, accuracy: acc, id: p.id, salt: 2)))
        }
        return Array(out.sorted(using: sort).prefix(400))
    }

    var body: some View {
        let w = store.w
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                ScreenHeader(title: "Transfers", subtitle: "\(w.nextWindowText) • budget \(Fmt.money(w.userClub.transferBudget)) • wage room \(Fmt.money(max(0, w.userClub.wageBudget - w.wageBill(w.userClubId))))/wk")
                Spacer()
                Picker("", selection: $tab) { Text("Player Search").tag(0); Text("Free Agents").tag(1); Text("Bids & Offers").tag(2); Text("Shortlist").tag(3); Text("Deals").tag(4) }.pickerStyle(.segmented).frame(width: 520)
            }
            if tab <= 1 || tab == 3 { market(w) }
            else if tab == 2 { bids(w) }
            else { deals(w) }
        }.padding(14)
        .sheet(item: Binding(get: { termsOffer.map { IntID(id: $0) } }, set: { termsOffer = $0?.id })) { x in TermsSheet(offerId: x.id).environmentObject(store) }
    }

    func market(_ w: World) -> some View {
        let data = rows(w)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TextField("Search name", text: $search).textFieldStyle(.roundedBorder).frame(width: 160)
                Picker("Position", selection: $posFilter) { Text("Any position").tag(Position?.none); ForEach(Position.allCases) { Text($0.rawValue).tag(Optional($0)) } }.frame(width: 160)
                Picker("Nationality", selection: $nation) { Text("Any").tag("Any"); ForEach(WorldData.nationalities, id: \.self) { Text($0).tag($0) } }.frame(width: 190)
                Picker("Contract", selection: $expiry) { Text("Any contract").tag(0); Text("Expiring this season").tag(1); Text("Expiring ≤ 2 yrs").tag(2) }.frame(width: 190)
                Toggle("Free agents", isOn: $freeOnly).toggleStyle(.checkbox)
            }
            HStack(spacing: 14) {
                HStack { Text("Age \(Int(minAge))–\(Int(maxAge))").font(.caption).frame(width: 70); Slider(value: $minAge, in: 15...40, step: 1).frame(width: 90); Slider(value: $maxAge, in: 15...40, step: 1).frame(width: 90) }
                HStack { Text("Min rating \(Int(minOvr))").font(.caption).frame(width: 90); Slider(value: $minOvr, in: 0...90, step: 1).frame(width: 120) }
                HStack { Text("Max value \(Int(maxValue))M").font(.caption).frame(width: 100); Slider(value: $maxValue, in: 1...200, step: 1).frame(width: 120) }
                Text("\(data.count) players").font(.caption).foregroundStyle(.secondary)
            }
            Table(data, selection: $selected, sortOrder: $sort) {
                TableColumn("Pos") { r in PosTag(pos: r.p.position) }.width(46)
                TableColumn("Name", value: \.nameKey) { r in Text(r.p.name) }.width(min: 130, ideal: 160)
                TableColumn("Age", value: \.age) { r in Text("\(r.age)").monospacedDigit() }.width(34)
                TableColumn("Nat", value: \.natKey) { r in Text(r.p.nationality.prefix(3).uppercased()).font(.caption) }.width(36)
                TableColumn("Club", value: \.club) { r in Text(r.club).lineLimit(1) }.width(min: 110, ideal: 150)
                TableColumn("OVR", value: \.ovr) { r in RatingBadge(value: r.ovr) }.width(42)
                TableColumn("POT", value: \.pot) { r in RatingBadge(value: r.pot) }.width(42)
                TableColumn("Value", value: \.valueKey) { r in Text(Fmt.money(r.p.value)).monospacedDigit() }.width(70)
                TableColumn("Wage", value: \.wageKey) { r in Text(Fmt.money(r.p.wage)).monospacedDigit().foregroundStyle(.secondary) }.width(60)
                TableColumn("Ends", value: \.endKey) { r in Text("\(r.p.contractEnd)").monospacedDigit() }.width(44)
            }
            HStack {
                if let s = selected, w.players[s] != nil {
                    Button("View profile") { store.openPlayerId = s }
                } else { Text("Select a player").foregroundStyle(.secondary) }
                Spacer()
            }
        }
    }

    func bids(_ w: World) -> some View {
        let uid = w.userClubId
        let mine = w.transferOffers.filter { $0.buyer == uid && !$0.fromAI }.sorted { $0.created > $1.created }
        let incoming = w.transferOffers.filter { $0.seller == uid && $0.fromAI }.sorted { $0.created > $1.created }
        return ScrollView {
            VStack(spacing: 12) {
                Panel(title: "My bids") {
                    if mine.isEmpty { EmptyNote(text: "No bids yet. Find a player in Player Search and make an offer.") }
                    ForEach(mine.prefix(25)) { o in
                        HStack {
                            Text(w.players[o.playerId]?.name ?? "?").fontWeight(.semibold).frame(width: 160, alignment: .leading)
                            Text("\(o.kind.rawValue) • \(Fmt.money(o.fee))" + (o.instalments > 1 ? " in \(o.instalments) payments" : "")).font(.callout)
                            Spacer()
                            Pill(text: o.status.rawValue.uppercased(), color: o.status == .accepted ? Theme.good : (o.status == .rejected ? Theme.bad : (o.status == .completed ? Theme.accent : Theme.warn)))
                            if o.status == .accepted { Button("Negotiate terms") { termsOffer = o.id }.buttonStyle(.borderedProminent).tint(Theme.accent) }
                            if o.status == .countered { Button("Accept \(Fmt.money(o.counterFee))") { if let e = store.mutateReturning({ TransferEngine.acceptCounter(&$0, offerId: o.id) }) { store.say(e) } else { termsOffer = o.id } } }
                            if o.status == .pending { Button("Withdraw") { store.mutate { TransferEngine.withdraw(&$0, offerId: o.id) } } }
                        }
                    }
                }
                Panel(title: "Offers for my players") {
                    if incoming.isEmpty { EmptyNote(text: "No offers received.") }
                    ForEach(incoming.prefix(15)) { o in
                        HStack { Text(w.players[o.playerId]?.name ?? "?").fontWeight(.semibold); Text("from \(w.clubName(o.buyer)) • \(Fmt.money(o.fee))"); Spacer(); Pill(text: o.status.rawValue.uppercased())
                            if o.status == .pending { Button("Accept") { store.say(store.mutateReturning { TransferEngine.respondToAIOffer(&$0, offerId: o.id, reply: .accept) }) }; Button("Reject") { store.say(store.mutateReturning { TransferEngine.respondToAIOffer(&$0, offerId: o.id, reply: .reject) }) } } }
                    }
                }
            }
        }
    }

    func deals(_ w: World) -> some View {
        ScrollView {
            Panel(title: "Recent transfers across the league") {
                VStack(spacing: 2) {
                    ForEach(w.transfers.suffix(60).reversed()) { t in
                        HStack { Text(Fmt.date(t.date)).font(.caption).foregroundStyle(.secondary).frame(width: 90, alignment: .leading); Text(t.playerName).fontWeight(.semibold).frame(width: 150, alignment: .leading)
                            Text("\(t.fromName) → \(t.toName)"); Spacer(); Pill(text: t.kind.rawValue.uppercased()); Text(t.fee > 0 ? Fmt.money(t.fee) : "Free").monospacedDigit().frame(width: 80, alignment: .trailing) }
                            .padding(.vertical, 2)
                    }
                }
            }
        }
    }
}

extension MarketRow {
    var nameKey: String { p.name }
    var natKey: String { p.nationality }
    var valueKey: Int { p.value }
    var wageKey: Int { p.wage }
    var endKey: Int { p.contractEnd }
}

// MARK: - Sheets

struct MoneyField: View {
    let title: String
    @Binding var value: Int
    var body: some View {
        HStack { Text(title).frame(width: 150, alignment: .leading)
            TextField("", value: $value, format: .number.grouping(.never)).textFieldStyle(.roundedBorder).frame(width: 130).multilineTextAlignment(.trailing)
            Text(Fmt.money(value)).font(.caption).foregroundStyle(.secondary).frame(width: 80, alignment: .leading) }
    }
}

struct BidSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) var dismiss
    let playerId: Int
    @State private var kind = DealKind.transfer
    @State private var fee = 0
    @State private var instalments = 1
    @State private var bonus = 0
    @State private var exchange = -1
    @State private var message = ""
    var body: some View {
        let w = store.w
        if let p = w.players[playerId] {
            let ask = TransferEngine.askingPrice(w, p, buyer: w.userClubId)
            VStack(alignment: .leading, spacing: 12) {
                Text("Offer for \(p.name)").font(.title2.bold())
                Text("\(w.clubName(p.clubId)) • value \(Fmt.money(p.value)) • likely asking \(Fmt.money(ask)) • your budget \(Fmt.money(w.userClub.transferBudget))").font(.caption).foregroundStyle(.secondary)
                Picker("Type", selection: $kind) { Text("Permanent transfer").tag(DealKind.transfer); Text("Loan until end of season").tag(DealKind.loan) }.pickerStyle(.segmented)
                MoneyField(title: kind == .loan ? "Loan fee" : "Transfer fee", value: $fee)
                if kind == .transfer {
                    Stepper("Yearly instalments: \(instalments)", value: $instalments, in: 1...3)
                    MoneyField(title: "Appearance bonus (20 apps)", value: $bonus)
                    Picker("Exchange player", selection: $exchange) { Text("None").tag(-1); ForEach(w.squad(of: w.userClubId).filter { $0.level != .youth }) { Text("\($0.name) (\($0.overall), \(Fmt.money($0.value)))").tag($0.id) } }
                } else { Text("Suggested loan fee ≈ \(Fmt.money(p.wage * 12)). The loaned player's wages are paid by your club.").font(.caption).foregroundStyle(.secondary) }
                if !message.isEmpty { Text(message).foregroundStyle(Theme.bad) }
                HStack { Spacer(); Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Submit offer") { if let e = store.mutateReturning({ TransferEngine.submitBid(&$0, buyer: $0.userClubId, playerId: playerId, kind: kind, fee: fee, instalments: instalments, bonus: bonus, exchange: exchange) }) { message = e } else { store.say("Offer sent to \(w.clubName(p.clubId)). They will respond within a few days."); dismiss() } }.buttonStyle(.borderedProminent).tint(Theme.accent) }
            }.padding(20).frame(width: 560).onAppear { fee = ask }
        }
    }
}

struct TermsSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) var dismiss
    let offerId: Int
    @State private var wage = 0
    @State private var years = 3
    @State private var signing = 0
    @State private var rounds = 0
    @State private var message = ""
    var body: some View {
        let w = store.w
        if let o = w.transferOffers.first(where: { $0.id == offerId }), let p = w.players[o.playerId] {
            VStack(alignment: .leading, spacing: 12) {
                Text(o.kind == .loan ? "Loan agreed: \(p.name)" : "Personal terms: \(p.name)").font(.title2.bold())
                Text("\(o.kind.rawValue) fee \(Fmt.money(o.fee)) agreed with \(w.clubName(o.seller)). \(p.name) currently earns \(Fmt.wage(p.wage)); expected \(Fmt.wage(Economy.demandedWage(p, club: w.userClub, date: w.date))).").font(.callout).foregroundStyle(.secondary)
                if o.kind == .loan {
                    Text("As a loan, \(p.name) keeps his existing wage (paid by you) until \(Fmt.date(o.loanEnd ?? w.date)).")
                    Button("Complete loan") { if let e = store.mutateReturning({ TransferEngine.completeUserDeal(&$0, offerId: offerId, wage: p.wage, years: 1, signing: 0) }) { message = e } else { dismiss() } }.buttonStyle(.borderedProminent)
                } else {
                    MoneyField(title: "Weekly wage", value: $wage)
                    Stepper("Contract length: \(years) years", value: $years, in: 1...5)
                    MoneyField(title: "Signing bonus", value: $signing)
                    Text("Your wage budget: \(Fmt.money(w.userClub.wageBudget))/wk, current bill \(Fmt.money(w.wageBill(w.userClubId)))/wk").font(.caption).foregroundStyle(.secondary)
                }
                if !message.isEmpty { Text(message).foregroundStyle(Theme.warn) }
                HStack { Button("Walk away") { store.mutate { TransferEngine.withdraw(&$0, offerId: offerId); Inbox.resolve(&$0, action: .playerTerms(offerId)) }; dismiss() }; Spacer(); Button("Later") { dismiss() }
                    if o.kind == .transfer { Button("Propose terms") { propose(w, o) }.buttonStyle(.borderedProminent).tint(Theme.accent) } }
            }.padding(20).frame(width: 560).onAppear { wage = Economy.demandedWage(p, club: w.userClub, date: w.date) }
        }
    }
    func propose(_ w: World, _ o: TransferOffer) {
        switch TransferEngine.playerTerms(w, o, wage: wage, years: years, signing: signing) {
        case .accepted: if let e = store.mutateReturning({ TransferEngine.completeUserDeal(&$0, offerId: offerId, wage: wage, years: years, signing: signing) }) { message = e } else { store.say("Deal complete!"); dismiss() }
        case .counter(let c): rounds += 1; wage = c; message = rounds >= 3 ? "The player is losing patience…" : "The player wants at least \(Fmt.wage(c))."
            if rounds > 3 { store.mutate { TransferEngine.withdraw(&$0, offerId: offerId) }; dismiss() }
        case .refused(let r): message = r
        }
    }
}

struct RenewalSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) var dismiss
    let playerId: Int
    @State private var wage = 0
    @State private var years = 3
    @State private var bonus = 0
    @State private var rounds = 0
    @State private var message = ""
    var body: some View {
        let w = store.w
        if let p = w.players[playerId] {
            VStack(alignment: .leading, spacing: 12) {
                Text("Contract talks: \(p.name)").font(.title2.bold())
                Text("Current deal: \(Fmt.wage(p.wage)) until June \(p.contractEnd). Expected: \(Fmt.wage(Economy.demandedWage(p, club: w.userClub, date: w.date))).").font(.callout).foregroundStyle(.secondary)
                MoneyField(title: "Weekly wage", value: $wage)
                Stepper("New length: \(years) years", value: $years, in: 1...5)
                MoneyField(title: "Loyalty bonus", value: $bonus)
                if !message.isEmpty { Text(message).foregroundStyle(Theme.warn) }
                HStack { Spacer(); Button("Cancel") { dismiss() }
                    Button("Offer contract") { go(w) }.buttonStyle(.borderedProminent).tint(Theme.accent) }
            }.padding(20).frame(width: 520).onAppear { wage = max(p.wage, Economy.demandedWage(p, club: w.userClub, date: w.date)) }
        }
    }
    func go(_ w: World) {
        switch TransferEngine.renewalTerms(w, playerId: playerId, wage: wage, years: years, bonus: bonus) {
        case .accepted: store.mutate { TransferEngine.applyRenewal(&$0, playerId: playerId, wage: wage, years: years, bonus: bonus) }; store.say("\(w.players[playerId]!.name) signed a new contract."); dismiss()
        case .counter(let c): rounds += 1; wage = c; message = "He'll sign for \(Fmt.wage(c))."; if rounds > 3 { dismiss() }
        case .refused(let r): message = r
        }
    }
}

struct FreeAgentSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) var dismiss
    let playerId: Int
    @State private var wage = 0
    @State private var years = 2
    @State private var signing = 0
    @State private var message = ""
    var body: some View {
        let w = store.w
        if let p = w.players[playerId] {
            VStack(alignment: .leading, spacing: 12) {
                Text("Sign free agent: \(p.name)").font(.title2.bold())
                Text("Asking about \(Fmt.wage(Economy.demandedWage(p, club: w.userClub, date: w.date))).").foregroundStyle(.secondary)
                MoneyField(title: "Weekly wage", value: $wage)
                Stepper("Contract: \(years) years", value: $years, in: 1...5)
                MoneyField(title: "Signing bonus", value: $signing)
                if !message.isEmpty { Text(message).foregroundStyle(Theme.warn) }
                HStack { Spacer(); Button("Cancel") { dismiss() }
                    Button("Sign") {
                        let demand = Economy.demandedWage(p, club: w.userClub, date: w.date)
                        if Double(wage) + Double(signing) / Double(years * 52) < Double(demand) * 0.95 { message = "He wants at least \(Fmt.wage(demand))."; return }
                        if let e = store.mutateReturning({ TransferEngine.signFreeAgent(&$0, clubId: $0.userClubId, playerId: playerId, wage: wage, years: years, signing: signing) }) { message = e } else { store.say("\(p.name) has signed."); dismiss() }
                    }.buttonStyle(.borderedProminent).tint(Theme.accent) }
            }.padding(20).frame(width: 500).onAppear { wage = Economy.demandedWage(p, club: w.userClub, date: w.date) }
        }
    }
}

// MARK: - Staff

struct StaffView: View {
    @EnvironmentObject var store: GameStore
    @State private var roleFilter: StaffRole?
    @State private var offers: [Int: Int] = [:]
    var body: some View {
        let w = store.w
        let mine = w.staffOf(w.userClubId)
        let free = w.staff.dict.values.filter { $0.clubId == -1 && (roleFilter == nil || $0.role == roleFilter!) }.sorted { $0.ability > $1.ability }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(title: "Staff", subtitle: "Weekly staff wages \(Fmt.money(w.staffWageBill(w.userClubId)))")
                if w.realMode { Text("Backroom staff at the 10 simulated divisions are real people from Transfermarkt; roles a club does not list, and free agents, are generated. Players abroad have no staff.").font(.caption).foregroundStyle(Theme.warn) }
                Panel(title: "My backroom team") {
                    VStack(spacing: 2) {
                        ForEach(StaffRole.allCases) { role in
                            let ss = mine.filter { $0.role == role }
                            VStack(alignment: .leading, spacing: 2) {
                                HStack { Text(role.rawValue).font(.callout.bold()); Text(role.blurb).font(.caption).foregroundStyle(.secondary) }
                                if ss.isEmpty { Text("Vacant").font(.caption).foregroundStyle(Theme.warn) }
                                ForEach(ss) { s in staffRow(s, hire: false) }
                            }.padding(.vertical, 4)
                        }
                    }
                }
                Panel(title: "Available staff", trailing: AnyView(Picker("", selection: $roleFilter) { Text("All roles").tag(StaffRole?.none); ForEach(StaffRole.allCases) { Text($0.rawValue).tag(Optional($0)) } }.frame(width: 220))) {
                    VStack(spacing: 2) { ForEach(free.prefix(30)) { s in staffRow(s, hire: true) } }
                }
            }.padding(14)
        }
    }
    func staffRow(_ s: Staff, hire: Bool) -> some View {
        HStack {
            HStack(spacing: 3) { Text(s.name); if s.real == true { Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(Theme.good).help("Real person (Transfermarkt)") } }.frame(width: 170, alignment: .leading)
            if hire { Pill(text: s.role.rawValue) }
            Text("Age \(s.age)").font(.caption).foregroundStyle(.secondary).frame(width: 52)
            HStack(spacing: 4) { Text("Ability").font(.caption); MeterBar(value: Double(s.ability) / 20, color: Theme.ratingColor(s.ability * 5)).frame(width: 70); Text("\(s.ability)").font(.caption.monospacedDigit()) }
            Text("Rep \(s.reputation)").font(.caption).foregroundStyle(.secondary).frame(width: 56)
            Text(Fmt.wage(s.wage)).font(.caption.monospacedDigit()).frame(width: 90)
            if !hire { Text("to \(s.contractEnd)").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            if hire { Button("Hire") { if let e = store.mutateReturning({ TransferEngine.hireStaff(&$0, staffId: s.id, wage: Int(Double(s.wage) * 1.0), years: 2) }) { store.say(e) } else { store.say("\(s.name) hired.") } } }
            else {
                Button("Extend 2y") { store.mutate { $0.staff[s.id]!.contractEnd = max($0.staff[s.id]!.contractEnd, $0.season + 1) + 2; $0.staff[s.id]!.wage = Int(Double($0.staff[s.id]!.wage) * 1.1) } }
                Button("Dismiss", role: .destructive) { store.mutate { TransferEngine.dismissStaff(&$0, staffId: s.id) } }
            }
        }.padding(.vertical, 1)
    }
}

// MARK: - Scouting

struct ScoutingView: View {
    @EnvironmentObject var store: GameStore
    @State private var scoutId = 0
    @State private var nationality = "Any"
    @State private var position: Position?
    @State private var minAge = 16
    @State private var maxAge = 34
    @State private var division = 0
    var body: some View {
        let w = store.w
        let scouts = w.staffOf(w.userClubId, role: .scout)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(title: "Scouting", subtitle: "Scouting network level \(w.userClub.scoutingLevel) • \(scouts.count) scout(s). Scouted players show accurate ratings.")
                Panel(title: "New assignment") {
                    if scouts.isEmpty { EmptyNote(text: "You have no scouts. Hire some in Staff.") } else {
                        HStack {
                            Picker("Scout", selection: $scoutId) { ForEach(scouts) { Text("\($0.name) (\($0.ability))").tag($0.id) } }.frame(width: 230)
                            Picker("Nationality", selection: $nationality) { Text("Any").tag("Any"); ForEach(WorldData.nationalities, id: \.self) { Text($0).tag($0) } }.frame(width: 190)
                            Picker("Position", selection: $position) { Text("Any").tag(Position?.none); ForEach(Position.allCases) { Text($0.rawValue).tag(Optional($0)) } }.frame(width: 140)
                            Picker("Where", selection: $division) { Text("Anywhere").tag(0); Text(w.leagueName(1)).tag(1); Text(w.leagueName(2)).tag(2); Text("Abroad").tag(3); Text("Free agents").tag(-1) }.frame(width: 160)
                        }
                        HStack { Stepper("Min age \(minAge)", value: $minAge, in: 15...40); Stepper("Max age \(maxAge)", value: $maxAge, in: 15...40)
                            Button("Assign") { let sid = scouts.contains { $0.id == scoutId } ? scoutId : scouts[0].id; store.mutate { let id = $0.scouting.nextId; $0.scouting.nextId += 1; $0.scouting.assignments.append(ScoutAssignment(id: id, scoutId: sid, nationality: nationality, position: position, minAge: minAge, maxAge: maxAge, division: division)) } }.buttonStyle(.borderedProminent).tint(Theme.accent) }
                    }
                }
                Panel(title: "Active assignments") {
                    if w.scouting.assignments.isEmpty { EmptyNote(text: "No active assignments. Scouts file reports every Monday.") }
                    ForEach(w.scouting.assignments) { a in
                        HStack { Text(w.staff[a.scoutId]?.name ?? "Scout").frame(width: 150, alignment: .leading)
                            Text("\(a.nationality) • \(a.position?.rawValue ?? "any pos") • age \(a.minAge)-\(a.maxAge) • \(a.division == 0 ? "anywhere" : (a.division == -1 ? "free agents" : "division \(a.division)"))").font(.callout)
                            Spacer(); Button("Remove") { store.mutate { m in m.scouting.assignments.removeAll { $0.id == a.id } } } }
                    }
                }
                Panel(title: "Scout reports (\(w.scouting.reports.count))") {
                    VStack(spacing: 6) {
                        ForEach(w.scouting.reports.prefix(30)) { r in
                            if let p = w.players[r.playerId] {
                                HoverRow(action: { store.openPlayerId = p.id }) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack { PosTag(pos: p.position); Text(p.name).fontWeight(.semibold); Text("\(w.clubName(p.clubId)) • \(Fmt.date(r.date))").font(.caption).foregroundStyle(.secondary); Spacer()
                                            Text(String(repeating: "★", count: Int(r.stars)) + String(repeating: "☆", count: 5 - Int(r.stars))).foregroundStyle(Theme.gold); Text("pot " + String(repeating: "★", count: Int(r.potentialStars))).font(.caption).foregroundStyle(Theme.gold) }
                                        Text("Strengths: \(r.strengths.joined(separator: ", ")) • Weaknesses: \(r.weaknesses.joined(separator: ", ")) • \(r.recommendation)").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }.padding(14)
        }
    }
}
