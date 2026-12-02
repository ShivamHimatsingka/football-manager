import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        let w = store.w, c = w.userClub
        let table = w.table(c.division)
        let pos = (table.firstIndex { $0.clubId == c.id } ?? 0) + 1
        let row = table.first { $0.clubId == c.id } ?? TableRow(clubId: c.id)
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 16) {
                    CrestView(club: c, size: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.name).font(.system(size: 28, weight: .bold))
                        Text("\(c.stadiumName) • \(Fmt.grouped(c.capacity)) seats • est. \(String(c.founded))").foregroundStyle(.secondary)
                        HStack { Pill(text: "DIVISION \(c.division)", color: Theme.accent); Pill(text: "\(pos)\(BoardEngine.ordinal(pos)) • \(row.points) pts", color: Theme.gold); Pill(text: c.style.rawValue) }
                    }
                    Spacer()
                    HStack(spacing: 24) {
                        StatTile(title: "Played", value: "\(row.played)"); StatTile(title: "W-D-L", value: "\(row.won)-\(row.drawn)-\(row.lost)"); StatTile(title: "GD", value: "\(row.gd >= 0 ? "+" : "")\(row.gd)")
                    }.frame(width: 260)
                }.card()
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) {
                        Panel(title: "League table", icon: "list.number") { MiniTable(division: c.division, around: c.id) }
                        Panel(title: "Recent results", icon: "sportscourt") {
                            let rs = w.recentResults(for: c.id, count: 5)
                            if rs.isEmpty { EmptyNote(text: "No matches played yet.") }
                            VStack(spacing: 2) { ForEach(rs) { f in FixtureLine(f: f, perspective: c.id).onTapGesture { if f.played { store.selection = .fixtures } } } }
                        }
                        Panel(title: "Upcoming fixtures", icon: "calendar") {
                            VStack(spacing: 2) { ForEach(w.upcoming(for: c.id, count: 5)) { f in FixtureLine(f: f, perspective: c.id) } }
                        }
                    }.frame(maxWidth: .infinity)
                    VStack(spacing: 14) {
                        Panel(title: "Squad overview", icon: "person.3") {
                            let sq = w.squad(of: c.id)
                            let inj = sq.filter { $0.isInjured(w.date) }, sus = sq.filter { $0.suspended > 0 }
                            VStack(alignment: .leading, spacing: 8) {
                                HStack { StatTile(title: "Team rating", value: "\(w.teamRating(c.id))"); StatTile(title: "Players", value: "\(sq.count)"); StatTile(title: "Injured", value: "\(inj.count)", color: inj.isEmpty ? .primary : Theme.bad); StatTile(title: "Suspended", value: "\(sus.count)") }
                                Text("Form leaders").font(.caption.bold()).foregroundStyle(.secondary)
                                ForEach(sq.filter { $0.stats.apps >= 2 }.sorted { $0.form > $1.form }.prefix(3)) { p in
                                    HoverRow(action: { store.openPlayerId = p.id }) { HStack { PosTag(pos: p.position); Text(p.name); Spacer(); PerfBadge(value: p.form) } }
                                }
                                ForEach(inj.prefix(3)) { p in HStack { Image(systemName: "cross.case.fill").foregroundStyle(Theme.bad); Text(p.name); Spacer(); Text("back \(Fmt.date(p.injuredUntil ?? w.date))").font(.caption).foregroundStyle(.secondary) } }
                            }
                        }
                        Panel(title: "Finances", icon: "banknote") {
                            let st = Fin.status(w, c)
                            VStack(alignment: .leading, spacing: 8) {
                                HStack { StatTile(title: "Balance", value: Fmt.money(c.balance), color: c.balance < 0 ? Theme.bad : .primary); StatTile(title: "Status", value: st.0, color: st.1 >= 3 ? Theme.good : (st.1 == 2 ? Theme.warn : Theme.bad)) }
                                HStack { StatTile(title: "Transfer budget", value: Fmt.money(c.transferBudget)); StatTile(title: "Wage room", value: Fmt.money(max(0, c.wageBudget - w.wageBill(c.id))) + "/w") }
                            }
                        }
                        Panel(title: "Board confidence", icon: "person.3.sequence") {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack { Text("Board").font(.caption); MeterBar(value: c.board.confidence / 100, color: c.board.confidence > 50 ? Theme.good : (c.board.confidence > 30 ? Theme.warn : Theme.bad)); Text("\(Int(c.board.confidence))%").font(.caption.monospacedDigit()) }
                                HStack { Text("Fans").font(.caption).frame(width: 30, alignment: .leading); MeterBar(value: c.board.fanMood / 100, color: Theme.gold); Text("\(Int(c.board.fanMood))%").font(.caption.monospacedDigit()) }
                                ForEach(c.board.objectives) { o in HStack(spacing: 6) { Image(systemName: o.status == .achieved ? "checkmark.circle.fill" : (o.status == .failed ? "xmark.circle.fill" : "target")).foregroundStyle(o.status == .failed ? Theme.bad : Theme.accent); Text(o.text).font(.callout) } }
                            }
                        }
                    }.frame(maxWidth: .infinity)
                    VStack(spacing: 14) {
                        Panel(title: "Inbox", icon: "tray", trailing: AnyView(Button("Open") { store.selection = .inbox }.buttonStyle(.link))) {
                            VStack(spacing: 2) {
                                ForEach(w.messages.filter { !$0.read }.suffix(6).reversed()) { m in
                                    HoverRow(action: { store.selection = .inbox }) { HStack { Image(systemName: m.kind.icon).foregroundStyle(m.urgent ? Theme.bad : Theme.accent).frame(width: 18); VStack(alignment: .leading, spacing: 0) { Text(m.subject).font(.callout.weight(.semibold)).lineLimit(1); Text(m.sender).font(.caption).foregroundStyle(.secondary) } } }
                                }
                                if w.messages.allSatisfy({ $0.read }) { EmptyNote(text: "All caught up.") }
                            }
                        }
                        Panel(title: "News", icon: "newspaper") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(w.news.suffix(8).reversed()) { n in
                                    VStack(alignment: .leading, spacing: 1) { Text(n.headline).font(.callout.weight(n.importance > 1 ? .bold : .regular)); Text("\(n.category.rawValue) • \(Fmt.date(n.date))").font(.caption2).foregroundStyle(.secondary) }
                                }
                                if w.news.isEmpty { EmptyNote(text: "No news yet.") }
                            }
                        }
                    }.frame(maxWidth: .infinity)
                }
            }.padding(16)
        }
    }
}

struct FixtureLine: View {
    @EnvironmentObject var store: GameStore
    let f: Fixture; let perspective: Int
    var body: some View {
        let w = store.w
        let home = f.home == perspective
        let opp = home ? f.away : f.home
        HStack(spacing: 8) {
            Text(Fmt.date(f.date)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 84, alignment: .leading)
            Text(home ? "H" : "A").font(.caption.bold()).frame(width: 14)
            if let oc = w.clubs[opp] { CrestView(club: oc, size: 16) }
            Text(w.clubName(opp)).lineLimit(1)
            if f.isFriendly { Pill(text: "FRIENDLY") } else if f.isContinental { Pill(text: "CHAMPIONS CUP", color: Theme.accent) } else if f.isCup { Pill(text: "CUP", color: Theme.warn) }
            if w.isDerby(f.home, f.away) { Pill(text: "DERBY") }
            Spacer()
            if f.played {
                Text("\(f.hg)-\(f.ag)").font(.callout.bold().monospacedDigit())
                let r = f.result(for: perspective)
                Text(r).font(.system(size: 9, weight: .bold)).foregroundStyle(.white).frame(width: 16, height: 16).background(r == "W" ? Theme.good : (r == "D" ? Theme.warn : Theme.bad)).clipShape(RoundedRectangle(cornerRadius: 3))
            } else { Text(f.isFriendly ? "" : (f.isCup ? CupEngine.roundName(w, f) : "R\(f.round)")).font(.caption).foregroundStyle(.secondary) }
        }.font(.callout).padding(.vertical, 3)
    }
}

struct MiniTable: View {
    @EnvironmentObject var store: GameStore
    let division: Int; let around: Int
    var body: some View {
        let w = store.w
        let t = w.table(division)
        let idx = t.firstIndex { $0.clubId == around } ?? 0
        let lo = max(0, min(idx - 3, t.count - 7)), hi = min(t.count, lo + 7)
        VStack(spacing: 1) {
            ForEach(Array(t[lo..<hi].enumerated()), id: \.element.id) { i, r in
                HStack(spacing: 6) {
                    Text("\(lo + i + 1)").font(.caption.monospacedDigit()).frame(width: 20)
                    if let c = w.clubs[r.clubId] { CrestView(club: c, size: 16) }
                    Text(w.clubName(r.clubId)).lineLimit(1).fontWeight(r.clubId == around ? .bold : .regular)
                    Spacer()
                    Text("\(r.played)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 24)
                    Text("\(r.gd >= 0 ? "+" : "")\(r.gd)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 30)
                    Text("\(r.points)").font(.callout.bold().monospacedDigit()).frame(width: 30)
                }.padding(.vertical, 2).padding(.horizontal, 4).background(r.clubId == around ? Theme.accent.opacity(0.18) : .clear).clipShape(RoundedRectangle(cornerRadius: 3))
            }
        }
    }
}

// MARK: - Inbox

struct InboxView: View {
    @EnvironmentObject var store: GameStore
    @State private var selected: Int?
    @State private var filter: MessageKind?
    @State private var counterText = ""
    @State private var termsOffer: Int?
    @State private var renewPlayer: Int?
    @State private var reportFixture: Int?
    @State private var tab = 0
    var body: some View {
        let w = store.w
        let msgs = w.messages.reversed().filter { filter == nil || $0.kind == filter }
        VStack(spacing: 0) {
            Picker("", selection: $tab) { Text("Messages").tag(0); Text("News").tag(1) }.pickerStyle(.segmented).frame(width: 220).padding(8)
            if tab == 1 { NewsFeed() } else {
                HSplitView {
                    VStack(spacing: 0) {
                        Picker("Filter", selection: $filter) { Text("All messages").tag(MessageKind?.none); ForEach(MessageKind.allCases) { Text($0.rawValue).tag(Optional($0)) } }.padding(8)
                        List(Array(msgs), id: \.id, selection: $selected) { m in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: m.kind.icon).foregroundStyle(m.urgent && !m.resolved ? Theme.bad : Theme.accent).frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(m.subject).font(.callout.weight(m.read ? .regular : .bold)).lineLimit(1)
                                    Text("\(m.sender) • \(Fmt.date(m.date))").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if !m.read { Circle().fill(Theme.accent).frame(width: 7, height: 7) }
                            }.tag(m.id)
                        }.onChange(of: selected) { _, id in if let id { store.mutate { Inbox.markRead(&$0, id) } } }
                    }.frame(minWidth: 320, idealWidth: 380, maxWidth: 480)
                    ScrollView {
                        if let id = selected, let m = w.messages.first(where: { $0.id == id }) { detail(m, w) } else { EmptyNote(text: "Select a message.") }
                    }.frame(minWidth: 420)
                }
            }
        }
        .sheet(item: Binding(get: { termsOffer.map { IntID(id: $0) } }, set: { termsOffer = $0?.id })) { x in TermsSheet(offerId: x.id).environmentObject(store) }
        .sheet(item: Binding(get: { renewPlayer.map { IntID(id: $0) } }, set: { renewPlayer = $0?.id })) { x in RenewalSheet(playerId: x.id).environmentObject(store) }
        .sheet(item: Binding(get: { reportFixture.map { IntID(id: $0) } }, set: { reportFixture = $0?.id })) { x in MatchReportView(fixtureId: x.id).environmentObject(store).frame(minWidth: 900, minHeight: 640) }
    }

    @ViewBuilder func detail(_ m: Message, _ w: World) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(m.subject).font(.title2.bold())
            Text("\(m.sender) • \(Fmt.dateWithDay(m.date))").font(.caption).foregroundStyle(.secondary)
            Divider()
            Text(m.body).font(.body).textSelection(.enabled)
            if !m.resolved { actions(m, w) } else if m.action != .none { Pill(text: "RESOLVED", color: Theme.good) }
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder func actions(_ m: Message, _ w: World) -> some View {
        switch m.action {
        case .transferOffer(let id):
            if let o = w.transferOffers.first(where: { $0.id == id }), o.status == .pending {
                HStack {
                    Button("Accept \(Fmt.money(o.fee))") { store.say(store.mutateReturning { TransferEngine.respondToAIOffer(&$0, offerId: id, reply: .accept) }) }.buttonStyle(.borderedProminent).tint(Theme.accent)
                    Button("Reject") { store.say(store.mutateReturning { TransferEngine.respondToAIOffer(&$0, offerId: id, reply: .reject) }) }
                    TextField("Counter fee", text: $counterText).frame(width: 110).textFieldStyle(.roundedBorder)
                    Button("Counter") { if let v = Int(counterText.filter(\.isNumber)) { store.say(store.mutateReturning { TransferEngine.respondToAIOffer(&$0, offerId: id, reply: .counter(v)) }) } }
                }
            } else { Text("This offer is no longer available.").foregroundStyle(.secondary) }
        case .counterOffer(let id):
            HStack {
                Button("Accept counter-offer") { if let e = store.mutateReturning({ TransferEngine.acceptCounter(&$0, offerId: id) }) { store.say(e) } else { termsOffer = id } }.buttonStyle(.borderedProminent).tint(Theme.accent)
                Button("Withdraw") { store.mutate { TransferEngine.withdraw(&$0, offerId: id); Inbox.resolve(&$0, action: m.action) } }
            }
        case .playerTerms(let id): Button("Negotiate contract") { termsOffer = id }.buttonStyle(.borderedProminent).tint(Theme.accent)
        case .sponsorOffer: Button("Review offer") { store.selection = .sponsorships }.buttonStyle(.borderedProminent).tint(Theme.accent)
        case .renewContract(let pid): Button("Open contract talks") { renewPlayer = pid }.buttonStyle(.borderedProminent).tint(Theme.accent)
        case .player(let pid): Button("View player") { store.openPlayerId = pid }
        case .match(let fid): if w.fixtures.first(where: { $0.id == fid })?.played == true { Button("Match report") { reportFixture = fid } } else { Button("Go to Tactics") { store.selection = .tactics } }
        case .jobOffer(let cid):
            HStack {
                Button("Accept job at \(w.clubName(cid))") { store.mutate { BoardEngine.acceptJob(&$0, clubId: cid); Inbox.resolve(&$0, action: m.action) }; store.selection = .home }.buttonStyle(.borderedProminent).tint(Theme.accent)
                Button("Decline") { store.mutate { Inbox.resolve(&$0, action: m.action) } }
            }
        case .boardFunds(let amt): Button("Accept \(Fmt.money(amt))") { store.mutate { $0.clubs[$0.userClubId]!.transferBudget += amt; Inbox.resolve(&$0, action: m.action) } }.buttonStyle(.borderedProminent).tint(Theme.accent)
        default: EmptyView()
        }
    }
}

struct IntID: Identifiable { let id: Int }

struct NewsFeed: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        List(store.w.news.reversed()) { n in
            VStack(alignment: .leading, spacing: 3) {
                HStack { Pill(text: n.category.rawValue.uppercased(), color: Theme.accent); Text(Fmt.date(n.date)).font(.caption).foregroundStyle(.secondary) }
                Text(n.headline).font(.headline); Text(n.body).font(.callout).foregroundStyle(.secondary)
            }.padding(.vertical, 4)
        }
    }
}

extension GameStore {
    func mutateReturning<T>(_ f: (inout World) -> T) -> T { f(&world!) }
}
