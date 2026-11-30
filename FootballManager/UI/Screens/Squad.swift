import SwiftUI

struct SquadRowModel: Identifiable {
    let id: Int; let p: Player; let age: Int; let status: String
}

struct SquadView: View {
    @EnvironmentObject var store: GameStore
    @State private var tab = 0
    @State private var selected: Int?
    @State private var sort = [KeyPathComparator(\SquadRowModel.ovr, order: .reverse)]
    @State private var renew: Int?
    @State private var confirmRelease = false
    var tabs = ["First Team", "Reserves", "Youth Team", "Injured / Suspended", "Transfer Listed", "Loan Listed", "Out on Loan"]

    func rows(_ w: World) -> [SquadRowModel] {
        let uid = w.userClubId
        let all = w.players.dict.values.filter { !$0.retired && ($0.clubId == uid || $0.parentClubId == uid) }
        let list: [Player]
        switch tab {
        case 0: list = all.filter { $0.clubId == uid && $0.level == .first }
        case 1: list = all.filter { $0.clubId == uid && $0.level == .reserve }
        case 2: list = all.filter { $0.clubId == uid && $0.level == .youth }
        case 3: list = all.filter { $0.clubId == uid && ($0.isInjured(w.date) || $0.suspended > 0) }
        case 4: list = all.filter { $0.clubId == uid && $0.transferListed }
        case 5: list = all.filter { $0.clubId == uid && $0.loanListed }
        default: list = all.filter { $0.clubId != uid }
        }
        return list.map { SquadRowModel(id: $0.id, p: $0, age: $0.age(on: w.date), status: status($0, w)) }
    }
    func status(_ p: Player, _ w: World) -> String {
        if p.isInjured(w.date) { return "Injured (\(p.injuredUntil.map { max(1, $0 - w.date) } ?? 0)d)" }
        if p.suspended > 0 { return "Suspended (\(p.suspended))" }
        if p.isOnLoan && p.parentClubId != w.userClubId { return "On loan" }
        if p.transferListed { return "Transfer listed" }
        if p.loanListed { return "Loan listed" }
        return "Available"
    }

    var body: some View {
        let w = store.w
        let data = rows(w).sorted(using: sort)
        VStack(alignment: .leading, spacing: 8) {
            HStack { ScreenHeader(title: "Squad", subtitle: "\(w.squad(of: w.userClubId).count) players • wage bill \(Fmt.money(w.wageBill(w.userClubId)))/wk of \(Fmt.money(w.userClub.wageBudget))"); Spacer() }
            Picker("", selection: $tab) { ForEach(tabs.indices, id: \.self) { Text(tabs[$0]).tag($0) } }.pickerStyle(.segmented)
            Table(data, selection: $selected, sortOrder: $sort) {
                TableColumn("Pos") { r in PosTag(pos: r.p.position) }.width(46)
                TableColumn("Name", value: \.name) { r in
                    HStack(spacing: 6) { AvatarView(player: r.p, kitA: store.w.userClub.colorA, kitB: store.w.userClub.colorB, size: 22); Text(r.p.name).fontWeight(r.p.role == .keyPlayer ? .semibold : .regular); if r.p.unhappy { Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(Theme.warn).font(.caption) } }
                }.width(min: 140, ideal: 170)
                TableColumn("Age", value: \.age) { r in Text("\(r.age)").monospacedDigit() }.width(36)
                TableColumn("OVR", value: \.ovr) { r in RatingBadge(value: r.p.overall) }.width(44)
                TableColumn("POT", value: \.pot) { r in RatingBadge(value: r.p.potential) }.width(44)
                TableColumn("Fit", value: \.fit) { r in HStack { MeterBar(value: r.p.fitness / 100, color: r.p.fitness > 75 ? Theme.good : (r.p.fitness > 50 ? Theme.warn : Theme.bad)).frame(width: 40); } }.width(54)
                TableColumn("Morale", value: \.morale) { r in Image(systemName: r.p.morale > 75 ? "face.smiling" : (r.p.morale > 50 ? "minus.circle" : "face.dashed")).foregroundStyle(r.p.morale > 75 ? Theme.good : (r.p.morale > 50 ? Theme.warn : Theme.bad)) }.width(50)
                TableColumn("Form", value: \.form) { r in r.p.stats.apps > 0 ? AnyView(PerfBadge(value: r.p.form)) : AnyView(Text("-").foregroundStyle(.secondary)) }.width(46)
                TableColumn("Role") { r in Text(r.p.role.rawValue).font(.caption) }.width(min: 70, ideal: 90)
                TableColumn("Status", value: \.status) { r in Text(r.status).font(.caption).foregroundStyle(r.status == "Available" ? Color.secondary : Theme.warn) }.width(min: 90, ideal: 120)
            }
            .contextMenu(forSelectionType: Int.self) { _ in } primaryAction: { ids in if let id = ids.first { store.openPlayerId = id } }
            actionBar(w)
        }.padding(14)
        .sheet(item: Binding(get: { renew.map { IntID(id: $0) } }, set: { renew = $0?.id })) { x in RenewalSheet(playerId: x.id).environmentObject(store) }
        .confirmationDialog("Release this player?", isPresented: $confirmRelease) {
            Button("Release (pay settlement)", role: .destructive) { if let s = selected { store.mutate { if let pl = $0.players[s] { Decisions.departure(&$0, player: pl, club: pl.clubId, sold: false) }; Development.release(&$0, s, pay: true) }; selected = nil } }
        } message: { if let s = selected, let p = w.players[s] { Text("Contract settlement: \(Fmt.money(Economy.releaseCost(p, date: w.date))). This cannot be undone.") } }
    }

    @ViewBuilder func actionBar(_ w: World) -> some View {
        if let s = selected, let p = w.players[s], p.clubId == w.userClubId {
            HStack(spacing: 8) {
                Text(p.name).font(.headline)
                Button("Profile") { store.openPlayerId = s }
                Menu("Move to") { ForEach(SquadLevel.allCases) { l in Button(l.rawValue) { store.mutate { Decisions.setLevel(&$0, s, l) } } } }
                Menu("Role") { ForEach(SquadRole.allCases) { r in Button(r.rawValue) { store.mutate { Decisions.setRole(&$0, s, r) } } } }
                Button(p.transferListed ? "Remove from transfer list" : "Transfer list") { store.mutate { Decisions.setListing(&$0, s, transfer: !p.transferListed, loan: nil) } }
                Button(p.loanListed ? "Remove from loan list" : "Loan list") { store.mutate { Decisions.setListing(&$0, s, transfer: nil, loan: !p.loanListed) } }
                Button("Contract") { renew = s }
                Button("Release", role: .destructive) { confirmRelease = true }
                Spacer()
            }.card()
        } else { Text("Select a player for squad actions. Double-click a row to open the player profile.").font(.caption).foregroundStyle(.secondary) }
    }
}

extension SquadRowModel {
    var name: String { p.name }
    var ovr: Int { p.overall }
    var pot: Int { p.potential }
    var fit: Double { p.fitness }
    var morale: Double { p.morale }
    var form: Double { p.form }
}

// MARK: - Player profile

struct PlayerDetailView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) var dismiss
    let playerId: Int
    @State private var bid: Int?
    @State private var renew: Int?
    @State private var sign: Int?
    var body: some View {
        let w = store.w
        if let p = w.players[playerId] {
            let own = p.clubId == w.userClubId
            let acc = ScoutingEngine.accuracy(w, p.id)
            let age = p.age(on: w.date)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 12) { AvatarView(player: p, kitA: w.clubs[p.clubId]?.colorA ?? 0x555555, kitB: w.clubs[p.clubId]?.colorB ?? 0xFFFFFF, size: 84); Text(p.name).font(.system(size: 26, weight: .bold)) }
                            HStack { PosTag(pos: p.position); Text(p.position.fullName); Text("• \(age) yrs • \(p.nationality) • \(p.foot.rawValue) foot • #\(p.shirt)").foregroundStyle(.secondary) }
                            HStack { if let c = w.clubs[p.clubId] { CrestView(club: c, size: 18); Text(c.name) } else { Text("Free agent") }
                                if p.isOnLoan { Pill(text: "ON LOAN FROM \(w.clubShort(p.parentClubId ?? -1))", color: Theme.warn) }
                                Pill(text: p.personality.rawValue.uppercased()); Pill(text: p.role.rawValue.uppercased(), color: Theme.accent); if w.realMode && !p.isReal { Pill(text: "GENERATED ACADEMY PLAYER", color: Theme.warn) } else if w.realMode { Pill(text: "REAL PLAYER • ratings estimated", color: Theme.good) } }
                            Text(p.personality.blurb).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 6) {
                            HStack(spacing: 16) {
                                VStack { Text("OVERALL").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary); RatingBadge(value: ScoutingEngine.fuzz(p.overall, accuracy: acc, id: p.id, salt: 1)).scaleEffect(1.4) }
                                VStack { Text("POTENTIAL").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary); RatingBadge(value: ScoutingEngine.fuzz(p.potential, accuracy: acc, id: p.id, salt: 2)).scaleEffect(1.4) }
                            }
                            if acc < 0.95 { Text("Scouting accuracy \(Int(acc * 100))% – values are estimates").font(.caption2).foregroundStyle(Theme.warn) }
                        }.padding(.trailing, 10)
                    }
                    HStack(spacing: 14) {
                        StatTile(title: "Market value", value: Fmt.money(p.value)); StatTile(title: "Wage", value: Fmt.wage(p.wage)); StatTile(title: "Contract", value: "to Jun \(p.contractEnd)")
                        StatTile(title: "Fitness", value: "\(Int(p.fitness))%"); StatTile(title: "Morale", value: "\(Int(p.morale))%"); StatTile(title: "Sharpness", value: "\(Int(p.sharpness))%")
                        StatTile(title: "Form", value: p.stats.apps > 0 ? Fmt.dec(p.form) : "-")
                    }.card()
                    if p.isInjured(w.date) { Label("Injured: \(p.injuryName ?? "") – back \(Fmt.date(p.injuredUntil ?? w.date))", systemImage: "cross.case.fill").foregroundStyle(Theme.bad) }
                    if p.suspended > 0 { Label("Suspended for \(p.suspended) match(es)", systemImage: "hand.raised.fill").foregroundStyle(Theme.warn) }
                    HStack(alignment: .top, spacing: 14) {
                        ForEach([AttrGroup.technical, .mental, .physical, .goalkeeping], id: \.rawValue) { g in
                            Panel(title: g.rawValue) {
                                VStack(spacing: 5) {
                                    ForEach(Attr.allCases.filter { $0.group == g && (p.position == .GK || g != .goalkeeping || true) }, id: \.rawValue) { a in AttrRow(label: a.label, value: ScoutingEngine.fuzz(p.attrs[a], accuracy: acc, id: p.id, salt: 10 + a.rawValue)) }
                                }
                            }
                        }
                    }
                    Panel(title: "Statistics") {
                        VStack(spacing: 2) {
                            HStack { Text("Season").frame(width: 130, alignment: .leading); ForEach(["Apps", "Goals", "Ast", "CS", "Yel", "Red", "Avg"], id: \.self) { Text($0).frame(width: 46) } }.font(.caption.bold()).foregroundStyle(.secondary)
                            statLine("This season", p.stats)
                            ForEach(p.history.suffix(6).reversed()) { h in statLine("\(Fmt.season(h.season)) \(String(h.clubName.prefix(8)))", h.stats) }
                            statLine("Career", p.career)
                        }
                    }
                    HStack(spacing: 8) {
                        if own {
                            Button("Contract talks") { renew = p.id }
                            Menu("Instruction: \(p.instruction.rawValue)") { ForEach(PlayerInstruction.allCases) { i in Button(i.rawValue) { store.mutate { $0.players[p.id]!.instruction = i } } } }
                        } else if p.clubId == -1 { Button("Offer contract") { sign = p.id }.buttonStyle(.borderedProminent).tint(Theme.accent) }
                        else { Button("Make bid / loan offer") { bid = p.id }.buttonStyle(.borderedProminent).tint(Theme.accent) }
                        Button(w.scouting.shortlist.contains(p.id) ? "Remove from shortlist" : "Add to shortlist") { store.mutate { if let i = $0.scouting.shortlist.firstIndex(of: p.id) { $0.scouting.shortlist.remove(at: i) } else { $0.scouting.shortlist.append(p.id) } } }
                        Spacer(); Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                    }
                }.padding(20)
            }
            .sheet(item: Binding(get: { bid.map { IntID(id: $0) } }, set: { bid = $0?.id })) { x in BidSheet(playerId: x.id).environmentObject(store) }
            .sheet(item: Binding(get: { renew.map { IntID(id: $0) } }, set: { renew = $0?.id })) { x in RenewalSheet(playerId: x.id).environmentObject(store) }
            .sheet(item: Binding(get: { sign.map { IntID(id: $0) } }, set: { sign = $0?.id })) { x in FreeAgentSheet(playerId: x.id).environmentObject(store) }
        } else { EmptyNote(text: "Player not found.") }
    }
    func statLine(_ title: String, _ s: PlayerStats) -> some View {
        HStack { Text(title).frame(width: 130, alignment: .leading)
            Group { Text("\(s.apps)"); Text("\(s.goals)"); Text("\(s.assists)"); Text("\(s.cleanSheets)"); Text("\(s.yellow)"); Text("\(s.red)"); Text(s.apps > 0 ? Fmt.dec(s.avgRating, 2) : "-") }.frame(width: 46).monospacedDigit()
        }.font(.callout)
    }
}

// MARK: - Tactics

struct TacticsView: View {
    @EnvironmentObject var store: GameStore
    var body: some View { TacticsEditor().padding(14) }
}

