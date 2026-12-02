import SwiftUI
import Charts

struct MonthPoint: Identifiable { let id: Int; let label: String; let value: Int; let kind: String }

struct FinancesView: View {
    @EnvironmentObject var store: GameStore
    @State private var tab = 0
    var body: some View {
        let w = store.w, c = w.userClub
        let book = w.books[c.id] ?? FinanceBook()
        let nowKey = w.date.monthKey
        let seasonStartKey = GameDate(w.season, 7, 1).monthKey
        let inc = book.income(since: seasonStartKey), exp = book.expense(since: seasonStartKey)
        let months = book.monthly.filter { $0.key < nowKey }.suffix(12)
        let last3 = book.monthly.filter { $0.key < nowKey }.suffix(3)
        let avgNet = last3.isEmpty ? Fin.monthlyIncomeEstimate(w, c) - Fin.monthlyCosts(w, c).reduce(0) { $0 + $1.1 } : last3.reduce(0) { $0 + $1.net } / last3.count
        let st = Fin.status(w, c)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack { ScreenHeader(title: "Finances", subtitle: "Season \(w.seasonLabel()) • status: \(st.0)"); Spacer()
                    Button("Request board funds") { store.say(store.mutateReturning { BoardEngine.requestFunds(&$0) }) }
                    Picker("", selection: $tab) { Text("Overview").tag(0); Text("Ledger").tag(1); Text("Monthly reports").tag(2) }.pickerStyle(.segmented).frame(width: 300) }
                if tab == 0 {
                    HStack(spacing: 12) {
                        StatTile(title: "Bank balance", value: Fmt.money(c.balance), color: c.balance < 0 ? Theme.bad : .primary).card()
                        StatTile(title: "Season income", value: Fmt.money(inc), color: Theme.good).card()
                        StatTile(title: "Season spending", value: Fmt.money(exp), color: Theme.bad).card()
                        StatTile(title: "Last month", value: Fmt.money(months.last?.net ?? 0), color: (months.last?.net ?? 0) >= 0 ? Theme.good : Theme.bad).card()
                        StatTile(title: "Annual result", value: Fmt.money(inc - exp)).card()
                        StatTile(title: "Debt", value: Fmt.money(c.debt), color: c.debt > 0 ? Theme.warn : .primary).card()
                    }
                    HStack(spacing: 12) {
                        StatTile(title: "Transfer budget", value: Fmt.money(c.transferBudget)).card()
                        StatTile(title: "Wage budget", value: Fmt.money(c.wageBudget) + "/w", sub: "Bill \(Fmt.money(w.wageBill(c.id)))/w").card()
                        StatTile(title: "Wage capacity left", value: Fmt.money(max(0, c.wageBudget - w.wageBill(c.id))) + "/w", color: c.wageBudget < w.wageBill(c.id) ? Theme.bad : .primary).card()
                        StatTile(title: "Board spending limit", value: Fmt.money(min(c.transferBudget, max(0, c.balance + c.balance / 2)))).card()
                        StatTile(title: "Available funds", value: Fmt.money(min(c.transferBudget, max(0, c.balance)))).card()
                    }
                    HStack(alignment: .top, spacing: 12) {
                        Panel(title: "Income vs expenditure (12 months)", icon: "chart.bar") {
                            Chart {
                                ForEach(Array(months)) { m in
                                    BarMark(x: .value("Month", Fmt.monthYear(m.key)), y: .value("Income", m.income)).foregroundStyle(Theme.good).position(by: .value("Type", "Income"))
                                    BarMark(x: .value("Month", Fmt.monthYear(m.key)), y: .value("Spend", m.expense)).foregroundStyle(Theme.bad).position(by: .value("Type", "Expenditure"))
                                }
                            }.chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let i = v.as(Int.self) { Text(Fmt.money(i)) } } } }.frame(height: 220)
                        }
                        Panel(title: "Balance projection (12 months)", icon: "chart.line.uptrend.xyaxis") {
                            let pts = projection(c.balance, avgNet, w)
                            Chart(pts) { p in
                                LineMark(x: .value("Month", p.label), y: .value("Balance", p.value)).foregroundStyle(Theme.accent).interpolationMethod(.monotone)
                                AreaMark(x: .value("Month", p.label), y: .value("Balance", p.value)).foregroundStyle(Theme.accent.opacity(0.15))
                                RuleMark(y: .value("Zero", 0)).foregroundStyle(Theme.bad.opacity(0.5))
                            }.chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) }
                            .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let i = v.as(Int.self) { Text(Fmt.money(i)) } } } }.frame(height: 220)
                            Text("Assumes recent average monthly result of \(Fmt.money(avgNet)).").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    HStack(alignment: .top, spacing: 12) {
                        breakdown("Income (12 months)", FinCat.incomeCats, book, nowKey - 12, Theme.good)
                        breakdown("Expenditure (12 months)", FinCat.expenseCats, book, nowKey - 12, Theme.bad)
                    }
                } else if tab == 1 {
                    Panel(title: "Transaction ledger (latest \(min(book.transactions.count, 150)))") {
                        VStack(spacing: 0) {
                            ForEach(book.transactions.suffix(150).reversed()) { t in
                                HStack { Text(Fmt.date(t.date)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 90, alignment: .leading); Text(t.cat.rawValue).font(.caption).frame(width: 130, alignment: .leading); Text(t.text).font(.callout).lineLimit(1); Spacer()
                                    Text((t.amount >= 0 ? "+" : "") + Fmt.money(t.amount)).font(.callout.monospacedDigit()).foregroundStyle(t.amount >= 0 ? Theme.good : Theme.bad) }.padding(.vertical, 2)
                                Divider().opacity(0.4)
                            }
                        }
                    }
                } else {
                    ForEach(Array(book.monthly.suffix(12).reversed())) { m in
                        Panel(title: Fmt.monthYear(m.key) + "   net " + Fmt.money(m.net)) {
                            HStack(alignment: .top, spacing: 20) {
                                VStack(alignment: .leading) { Text("Income \(Fmt.money(m.income))").bold().foregroundStyle(Theme.good); ForEach(FinCat.incomeCats.filter { (m.items[$0.rawValue] ?? 0) != 0 }) { c in HStack { Text(c.rawValue); Spacer(); Text(Fmt.money(m.items[c.rawValue] ?? 0)).monospacedDigit() }.font(.callout) } }.frame(maxWidth: .infinity)
                                VStack(alignment: .leading) { Text("Expenditure \(Fmt.money(m.expense))").bold().foregroundStyle(Theme.bad); ForEach(FinCat.expenseCats.filter { (m.items[$0.rawValue] ?? 0) != 0 }) { c in HStack { Text(c.rawValue); Spacer(); Text(Fmt.money(-(m.items[c.rawValue] ?? 0))).monospacedDigit() }.font(.callout) } }.frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }.padding(14)
        }
    }

    func projection(_ bal: Int, _ net: Int, _ w: World) -> [MonthPoint] {
        var out: [MonthPoint] = []; var b = bal; var key = w.date.monthKey
        for i in 0..<13 { out.append(MonthPoint(id: i, label: Fmt.monthYear(key), value: b, kind: "")); b += net; key += 1 }
        return out
    }

    func breakdown(_ title: String, _ cats: [FinCat], _ book: FinanceBook, _ since: Int, _ color: Color) -> some View {
        let items = cats.map { ($0, abs(book.total(for: $0, since: since))) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
        let total = max(1, items.reduce(0) { $0 + $1.1 })
        return Panel(title: title) {
            VStack(spacing: 5) {
                ForEach(items, id: \.0.rawValue) { cat, v in HStack { Text(cat.rawValue).font(.callout).frame(width: 150, alignment: .leading); MeterBar(value: Double(v) / Double(total), color: color); Text(Fmt.money(v)).font(.callout.monospacedDigit()).frame(width: 80, alignment: .trailing) } }
                if items.isEmpty { EmptyNote(text: "No data yet.") }
            }
        }.frame(maxWidth: .infinity)
    }
}

// MARK: - Sponsorships

struct SponsorshipsView: View {
    @EnvironmentObject var store: GameStore
    @State private var negotiating: Int?
    var body: some View {
        let w = store.w, uid = w.userClubId
        let deals = w.deals.filter { $0.clubId == uid }
        let offers = w.sponsorOffers.filter { $0.clubId == uid }.sorted { Double($0.annual * $0.years + $0.signingBonus) > Double($1.annual * $1.years + $1.signingBonus) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(title: "Sponsorships", subtitle: "Annual sponsorship income \(Fmt.money(deals.reduce(0) { $0 + $1.annual })) • sponsors judge you on reputation, division, league position, form and fanbase")
                Panel(title: "Current agreements") {
                    VStack(spacing: 0) {
                        ForEach(SponsorSlot.allCases) { slot in
                            let ds = deals.filter { $0.slot == slot }
                            HStack(alignment: .top) {
                                Label(slot.rawValue, systemImage: slot.icon).frame(width: 220, alignment: .leading).font(.callout.weight(.semibold))
                                VStack(alignment: .leading, spacing: 4) {
                                    if ds.isEmpty { Text("No sponsor — offers will arrive as your standing grows").font(.callout).foregroundStyle(Theme.warn) }
                                    ForEach(ds) { d in
                                        VStack(alignment: .leading, spacing: 1) {
                                            HStack { Text(d.sponsor).fontWeight(.semibold); Text("\(Fmt.money(d.annual)) / year").monospacedDigit(); Spacer(); Text("until \(Fmt.date(d.end))").font(.caption).foregroundStyle(.secondary)
                                                if d.end.day - w.date.day < 120 { Pill(text: "RENEWAL DUE", color: Theme.warn) } }
                                            Text("Bonuses: " + d.bonuses.map { "\($0.kind.rawValue) \(Fmt.money($0.amount))" }.joined(separator: " • ")).font(.caption).foregroundStyle(.secondary)
                                            Text(d.conditions.joined(separator: " ")).font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }.padding(.vertical, 6)
                            Divider().opacity(0.5)
                        }
                    }
                }
                Panel(title: "Offers on the table (\(offers.count)) – ranked by total contract value") {
                    if offers.isEmpty { EmptyNote(text: "No open offers. Sponsors approach you monthly.") }
                    VStack(spacing: 8) {
                        ForEach(offers) { o in
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack { Text(o.sponsor).font(.headline); Pill(text: o.slot.rawValue.uppercased(), color: Theme.accent); if o.isRenewal { Pill(text: "RENEWAL", color: Theme.gold) } }
                                    Text("\(Fmt.money(o.annual))/yr × \(o.years) yr + \(Fmt.money(o.signingBonus)) signing = \(Fmt.money(o.annual * o.years + o.signingBonus)) total").font(.callout.monospacedDigit())
                                    Text("Bonuses: " + o.bonuses.map { "\($0.kind.rawValue) \(Fmt.money($0.amount))" }.joined(separator: " • ")).font(.caption).foregroundStyle(.secondary)
                                    Text(o.conditions.joined(separator: " ") + "  Expires \(Fmt.date(o.expires)). Negotiation round \(o.round)/3.").font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Negotiate") { negotiating = o.id }
                                Button("Accept") { store.mutate { SponsorEngine.accept(&$0, offerId: o.id) }; store.say("Signed with \(o.sponsor).") }.buttonStyle(.borderedProminent).tint(Theme.accent)
                                Button("Reject") { store.mutate { $0.sponsorOffers.removeAll { x in x.id == o.id } } }
                            }.card()
                        }
                    }
                }
            }.padding(14)
        }
        .sheet(item: Binding(get: { negotiating.map { IntID(id: $0) } }, set: { negotiating = $0?.id })) { x in NegotiateSheet(offerId: x.id).environmentObject(store) }
    }
}

struct NegotiateSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) var dismiss
    let offerId: Int
    @State private var annual = 0
    @State private var years = 3
    @State private var message = ""
    var body: some View {
        if let o = store.w.sponsorOffers.first(where: { $0.id == offerId }) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Negotiate with \(o.sponsor)").font(.title2.bold())
                Text("Current offer: \(Fmt.money(o.annual))/yr for \(o.years) years. The sponsor prefers about \(o.preferredYears) years; round \(o.round + 1) of 3.").font(.callout).foregroundStyle(.secondary)
                MoneyField(title: "Annual payment", value: $annual)
                Stepper("Duration: \(years) years", value: $years, in: 1...5)
                Text("Total value: \(Fmt.money(annual * years + o.signingBonus))").font(.callout)
                if !message.isEmpty { Text(message).foregroundStyle(Theme.warn) }
                HStack { Spacer(); Button("Close") { dismiss() }
                    Button("Counter-propose") {
                        let r = store.mutateReturning { SponsorEngine.negotiate(&$0, offerId: offerId, annual: annual, years: years) }
                        switch r {
                        case .accepted: store.say("\(o.sponsor) accepted your terms!"); dismiss()
                        case .counter(let a, let y): message = "\(o.sponsor) counter with \(Fmt.money(a))/yr for \(y) years."; annual = a
                        case .walkedAway: store.say("\(o.sponsor) have walked away from the negotiation."); dismiss()
                        }
                    }.buttonStyle(.borderedProminent).tint(Theme.accent) }
            }.padding(20).frame(width: 520).onAppear { annual = o.annual; years = o.years }
        }
    }
}

// MARK: - Club

struct ClubView: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        let w = store.w, c = w.userClub
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) { CrestView(club: c, size: 56); VStack(alignment: .leading) { Text(c.name).font(.title.bold()); Text("\(c.city) • founded \(String(c.founded)) • \(c.identity)").foregroundStyle(.secondary) } }
                HStack(alignment: .top, spacing: 12) {
                    Panel(title: "Identity & profile") {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack { StatTile(title: "Reputation", value: "\(c.reputation)"); StatTile(title: "Fanbase", value: Fmt.grouped(c.fanbase)); StatTile(title: "Avg attendance", value: Fmt.grouped(c.avgAttendance)) }
                            HStack { StatTile(title: "Stadium", value: c.stadiumName, sub: "\(Fmt.grouped(c.capacity)) seats"); StatTile(title: "Season tickets", value: Fmt.grouped(c.seasonTicketHolders)); StatTile(title: "Philosophy", value: c.style.rawValue) }
                            HStack { Text("Ticket price"); Stepper("\(Fmt.money(c.ticketPrice))", value: Binding(get: { c.ticketPrice }, set: { v in store.mutate { $0.clubs[$0.userClubId]!.ticketPrice = v } }), in: 5...120, step: 1) }
                            Text("Market price for a club of your standing ≈ \(Fmt.money(Int(Decisions.referencePrice(c)))). Above it, demand and fan mood fall; below it, the ground fills and fans are happier.").font(.caption).foregroundStyle(.secondary)
                            Text("Honours: " + (c.honours.isEmpty ? "none yet this era (\(c.titles) historic titles)" : c.honours.map { "\(Fmt.season($0.season)) \($0.title)" }.joined(separator: ", "))).font(.caption)
                        }
                    }
                    Panel(title: "Board & ownership", icon: "person.3") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Owner: \(c.board.ownerName)\(w.realMode && c.board.ownerReal != true ? " (generated)" : "")").font(.callout.weight(.semibold))
                            HStack { StatTile(title: "Owner wealth", value: "\(c.board.ownerWealth)/100"); StatTile(title: "Ambition", value: "\(c.board.ambition)/100"); StatTile(title: "Warnings", value: "\(c.board.warnings)") }
                            HStack { Text("Confidence").frame(width: 90, alignment: .leading); MeterBar(value: c.board.confidence / 100, color: c.board.confidence > 50 ? Theme.good : Theme.bad); Text("\(Int(c.board.confidence))%").monospacedDigit() }
                            HStack { Text("Fan mood").frame(width: 90, alignment: .leading); MeterBar(value: c.board.fanMood / 100, color: Theme.gold); Text("\(Int(c.board.fanMood))%").monospacedDigit() }
                            Text("Season objectives").font(.caption.bold()).foregroundStyle(.secondary)
                            ForEach(c.board.objectives) { o in HStack { Image(systemName: o.status == .achieved ? "checkmark.circle.fill" : (o.status == .failed ? "xmark.circle.fill" : "circle.dashed")); Text(o.text) } }
                            Button("Request additional funds") { store.say(store.mutateReturning { BoardEngine.requestFunds(&$0) }) }
                        }
                    }
                }
                Panel(title: "Club development", icon: "hammer") {
                    VStack(spacing: 8) {
                        ForEach(ProjectKind.allCases) { k in
                            let cur: Int = { switch k { case .stadium: return c.capacity; case .training: return c.trainingLevel; case .youth: return c.youthLevel; case .scouting: return c.scoutingLevel; case .medical: return c.medicalLevel; case .commercial: return c.commercialLevel } }()
                            let u = Fin.upgradeCost(k, current: cur, capacity: c.capacity)
                            let proj = c.projects.first { $0.kind == k }
                            HStack {
                                Label(k.rawValue, systemImage: k.icon).frame(width: 220, alignment: .leading).font(.callout.weight(.semibold))
                                VStack(alignment: .leading, spacing: 1) {
                                    if k == .stadium { Text("Capacity \(Fmt.grouped(cur))").font(.callout) } else { HStack { Text("Level \(cur)/20").font(.callout); MeterBar(value: Double(cur) / 20, height: 5).frame(width: 100) } }
                                    Text(k.benefit).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let p = proj { Pill(text: "Completes \(Fmt.date(p.end))", color: Theme.warn) }
                                else if k != .stadium && cur >= 20 { Pill(text: "MAXIMUM", color: Theme.good) }
                                else { Button("Upgrade – \(Fmt.money(u.cost))") { if let e = store.mutateReturning({ Fin.startProject(&$0, clubId: $0.userClubId, kind: k) }) { store.say(e) } else { store.say("\(k.rawValue) project started.") } } }
                            }
                            Divider().opacity(0.4)
                        }
                    }
                }
            }.padding(14)
        }
    }
}
