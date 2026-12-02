import SwiftUI

struct LeagueTable: View {
    @EnvironmentObject var store: GameStore
    let division: Int
    var body: some View {
        let w = store.w, t = w.table(division), n = w.size(of: division)
        let slots = BoardEngine.relegationSlots(n)
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text("#").frame(width: 28); Text("Club").frame(maxWidth: .infinity, alignment: .leading)
                ForEach(["P", "W", "D", "L", "GF", "GA", "GD", "Pts"], id: \.self) { Text($0).frame(width: 36) }
                Text("Form").frame(width: 100)
            }.font(.caption.bold()).foregroundStyle(.secondary).padding(.vertical, 6)
            Divider()
            ForEach(Array(t.enumerated()), id: \.element.id) { i, r in
                let c = w.club(r.clubId)
                let zone: Color = division == 1 ? (i == 0 ? Theme.gold : (i >= n - slots ? Theme.bad : .clear)) : (i < slots ? Theme.good : .clear)
                HStack(spacing: 4) {
                    Text("\(i + 1)").frame(width: 28).font(.callout.monospacedDigit())
                    CrestView(club: c, size: 18)
                    Text(c.name).fontWeight(r.clubId == w.userClubId ? .bold : .regular).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach([r.played, r.won, r.drawn, r.lost, r.gf, r.ga, r.gd], id: \.self) { _ in EmptyView() }
                    Group { Text("\(r.played)"); Text("\(r.won)"); Text("\(r.drawn)"); Text("\(r.lost)"); Text("\(r.gf)"); Text("\(r.ga)"); Text("\(r.gd)") }.frame(width: 36).font(.callout.monospacedDigit())
                    Text("\(r.points)").frame(width: 36).font(.callout.bold().monospacedDigit())
                    FormDots(form: c.form).frame(width: 100, alignment: .leading)
                }.padding(.vertical, 4).background(r.clubId == w.userClubId ? Theme.accent.opacity(0.14) : .clear)
                .overlay(alignment: .leading) { Rectangle().fill(zone).frame(width: 3) }
                Divider().opacity(0.4)
            }
        }
    }
}

struct CompetitionsView: View {
    @EnvironmentObject var store: GameStore
    @State private var div = 1
    var body: some View {
        let w = store.w
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack { ScreenHeader(title: "Competitions", subtitle: "\(Fmt.season(w.season)) • 3 points for a win • top \(BoardEngine.promotionSlots(w.clubsPerDivision)) of the \(w.leagueName(2)) promoted, bottom \(BoardEngine.relegationSlots(w.clubsPerDivision)) of the \(w.leagueName(1)) relegated"); Spacer()
                    Picker("", selection: $div) {
                        Text(w.leagueName(1)).tag(1); Text(w.leagueName(2)).tag(2)
                        if w.cup != nil { Text(w.leagueName(9)).tag(9) }
                        if w.continental != nil { Text(CupEngine.continentalName).tag(8) }
                    }.pickerStyle(.segmented).frame(width: 240 + (w.cup != nil ? 110 : 0) + (w.continental != nil ? 120 : 0)) }
                if let kind = CupKind(code: div) { CupBracketView(kind: kind) } else {
                HStack(alignment: .top, spacing: 12) {
                    Panel(title: "\(w.leagueName(div)) table") { LeagueTable(division: div) }.frame(maxWidth: .infinity)
                    VStack(spacing: 12) {
                        Panel(title: "Latest round") {
                            let played = w.fixtures.filter { $0.division == div && $0.played }
                            let lastRound = played.map { $0.round }.max() ?? 0
                            VStack(alignment: .leading, spacing: 3) {
                                Text(lastRound > 0 ? "Round \(lastRound)" : "No matches yet").font(.caption.bold()).foregroundStyle(.secondary)
                                ForEach(played.filter { $0.round == lastRound }) { f in
                                    HStack { Text(w.clubShort(f.home)).frame(width: 40, alignment: .trailing); Text("\(f.hg) - \(f.ag)").font(.callout.bold().monospacedDigit()).frame(width: 50); Text(w.clubShort(f.away)).frame(width: 40, alignment: .leading); Spacer() }
                                        .padding(.vertical, 1).background(f.involves(w.userClubId) ? Theme.accent.opacity(0.14) : .clear)
                                }
                            }
                        }
                        Panel(title: "Prize money") { VStack(alignment: .leading, spacing: 3) { Text(div == 1 ? "Champions: \(Fmt.money(w.clubsPerDivision * 450_000 + 3_000_000))" : "Top spots earn promotion + bonus").font(.callout); Text("Broadcast revenue per club ≈ \(Fmt.money(Fin.annualBroadcast(w, w.userClub))) per year", ).font(.caption).foregroundStyle(.secondary) } }
                    }.frame(width: 300)
                }
                }
            }.padding(14)
        }
    }
}

/// Knockout competition laid out round by round: every tie, its score (and penalties), the winner in bold, your club highlighted.
struct CupBracketView: View {
    @EnvironmentObject var store: GameStore
    let kind: CupKind
    var body: some View {
        let w = store.w
        if let st = CupEngine.state(w, kind) {
            let ties = w.fixtures.filter { $0.division == kind.code }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    if let c = st.winner { Label("Winners: \(w.clubName(c))", systemImage: "trophy.fill").font(.headline).foregroundStyle(Theme.accent) }
                    else { Text("Next: \(CupEngine.roundName(st.current, total: st.totalRounds)) on \(Fmt.dateWithDay(st.roundDates[min(st.current, st.roundDates.count) - 1]))").font(.headline) }
                    Spacer()
                    Text(kind == .continental ? "Participation \(Fmt.money(3_000_000)) • \(Fmt.money(2_000_000)) × round per win • winners \(Fmt.money(15_000_000))" : "Prize money grows each round • winners \(Fmt.money(2_500_000))").font(.caption).foregroundStyle(.secondary)
                }
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(1...st.totalRounds, id: \.self) { r in
                            let rt = ties.filter { $0.round == r }
                            VStack(alignment: .leading, spacing: 6) {
                                Text(CupEngine.roundName(r, total: st.totalRounds)).font(.caption.bold()).foregroundStyle(.secondary)
                                Text(Fmt.date(st.roundDates[r - 1])).font(.caption2).foregroundStyle(.tertiary)
                                if rt.isEmpty { Text("Draw after the previous round").font(.caption).foregroundStyle(.tertiary) }
                                ForEach(rt) { f in tie(w, f) }
                            }.frame(width: 196, alignment: .topLeading)
                        }
                    }.padding(.bottom, 6)
                }
            }.padding(12).background(Color.primary.opacity(0.03)).clipShape(RoundedRectangle(cornerRadius: 8))
        } else { EmptyNote(text: "Not running this season.") }
    }

    static func code(_ country: String) -> String {
        let m = ["England": "ENG", "Spain": "ESP", "Germany": "GER", "Italy": "ITA", "France": "FRA", "Netherlands": "NED", "Portugal": "POR", "Scotland": "SCO",
                 "Belgium": "BEL", "Turkey": "TUR", "Austria": "AUT", "Switzerland": "SUI", "Greece": "GRE", "Denmark": "DEN", "Czech Republic": "CZE",
                 "Croatia": "CRO", "Poland": "POL", "Norway": "NOR", "Sweden": "SWE"]
        return m[country] ?? String(country.prefix(3)).uppercased()
    }

    func tie(_ w: World, _ f: Fixture) -> some View {
        let win = CupEngine.winner(of: f)
        return VStack(alignment: .leading, spacing: 2) {
            ForEach([f.home, f.away], id: \.self) { id in
                HStack(spacing: 6) {
                    if let c = w.clubs[id] { CrestView(club: c, size: 14) }
                    Text(w.clubName(id)).lineLimit(1).fontWeight(win == id ? .bold : .regular).foregroundStyle(win != nil && win != id ? .secondary : .primary)
                    if kind == .continental, let c = w.clubs[id]?.country { Text(Self.code(c)).font(.system(size: 8, weight: .semibold)).foregroundStyle(.tertiary) }
                    Spacer()
                    if f.played { Text("\(id == f.home ? f.hg : f.ag)").font(.callout.monospacedDigit().bold()) }
                }
            }
            if f.played && f.hg == f.ag, let p = f.pensWinner { Text("\(w.clubShort(p)) win on penalties").font(.caption2).foregroundStyle(.secondary) }
        }
        .padding(6).background((f.involves(w.userClubId) ? Theme.accent.opacity(0.14) : Color.primary.opacity(0.04))).clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct FixturesView: View {
    @EnvironmentObject var store: GameStore
    @State private var mode = 0
    @State private var div = 1
    @State private var round = 1
    @State private var report: Int?
    var body: some View {
        let w = store.w
        VStack(alignment: .leading, spacing: 10) {
            HStack { ScreenHeader(title: "Fixtures & Results"); Spacer()
                Picker("", selection: $mode) { Text("My fixtures").tag(0); Text("All matches").tag(1) }.pickerStyle(.segmented).frame(width: 220)
                if mode == 1 {
                    let cupRounds = CupKind(code: div).flatMap { CupEngine.state(w, $0)?.totalRounds }
                    Picker("", selection: $div) { Text("Div 1").tag(1); Text("Div 2").tag(2); Text("Cup").tag(9); if w.continental != nil { Text("Champions Cup").tag(8) } }.pickerStyle(.segmented).frame(width: w.continental != nil ? 320 : 190)
                    Stepper(cupRounds.map { CupEngine.roundName(min(round, $0), total: $0) } ?? "Round \(round)", value: $round, in: 1...max(1, cupRounds ?? (w.clubsPerDivision - 1) * 2)).frame(width: 190) } }
            if mode == 0 {
                Panel(title: "Key dates", icon: "calendar.badge.clock") {
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 10) {
                        ForEach(KeyDates.upcoming(w), id: \.1) { d, text, icon in
                            VStack(alignment: .leading, spacing: 2) { Image(systemName: icon).foregroundStyle(Theme.accent); Text(text).font(.callout.weight(.semibold)).lineLimit(2); Text(Fmt.date(d) + " • in \(max(0, d - w.date))d").font(.caption).foregroundStyle(.secondary) }
                                .padding(10).frame(width: 190, alignment: .leading).background(Color.primary.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    } }
                }
            }
            let list = mode == 0 ? w.userFixtures() : w.fixtures.filter { $0.division == div && $0.round == round }
            List(list) { f in
                HStack {
                    Text(Fmt.dateWithDay(f.date)).font(.caption.monospacedDigit()).frame(width: 120, alignment: .leading).foregroundStyle(.secondary)
                    Text(w.clubName(f.home)).frame(maxWidth: .infinity, alignment: .trailing).fontWeight(f.home == w.userClubId ? .bold : .regular)
                    Text(f.played ? "\(f.hg) - \(f.ag)" : "v").font(.callout.bold().monospacedDigit()).frame(width: 60)
                    Text(w.clubName(f.away)).frame(maxWidth: .infinity, alignment: .leading).fontWeight(f.away == w.userClubId ? .bold : .regular)
                    // fixed-width tag column so the club names line up on every row
                    HStack(spacing: 4) {
                        if w.isDerby(f.home, f.away) { Pill(text: "DERBY", color: Theme.bad) }
                        if f.isFriendly { Pill(text: "FRIENDLY") } else if f.isCup { Pill(text: (f.isContinental ? "CC " : "") + CupEngine.roundName(w, f).uppercased(), color: f.isContinental ? Theme.accent : Theme.warn) } else { Text("R\(f.round)").font(.caption).foregroundStyle(.secondary).frame(width: 30, alignment: .trailing) }
                    }.frame(width: 150, alignment: .trailing)
                    if f.played, w.report(for: f.id) != nil { Button("Report") { report = f.id }.buttonStyle(.link) } else { Spacer().frame(width: 50) }
                }.padding(.vertical, 1).listRowBackground(f.involves(w.userClubId) ? Theme.accent.opacity(0.1) : Color.clear)
            }
        }.padding(14)
        .sheet(item: Binding(get: { report.map { IntID(id: $0) } }, set: { report = $0?.id })) { x in MatchReportView(fixtureId: x.id).environmentObject(store).frame(minWidth: 900, minHeight: 640) }
    }
}

struct StatRow: Identifiable { let id: Int; let name: String; let club: String; let value: Double; let text: String; let sub: String }

struct StatisticsView: View {
    @EnvironmentObject var store: GameStore
    @State private var tab = 0
    @State private var scope = 0 // season / career
    let tabs = ["Top scorers", "Top assists", "Clean sheets", "Average rating", "Appearances", "Most valuable", "Highest fees", "Records"]
    var body: some View {
        let w = store.w
        VStack(alignment: .leading, spacing: 10) {
            HStack { ScreenHeader(title: "Statistics Centre"); Spacer()
                if tab < 5 { Picker("", selection: $scope) { Text("This season").tag(0); Text("Career").tag(1) }.pickerStyle(.segmented).frame(width: 220) } }
            Picker("", selection: $tab) { ForEach(tabs.indices, id: \.self) { Text(tabs[$0]).tag($0) } }.pickerStyle(.segmented)
            if tab == 6 {
                List(w.transfers.filter { $0.kind == .transfer }.sorted { $0.fee > $1.fee }.prefix(30)) { t in
                    HStack { Text(t.playerName).fontWeight(.semibold).frame(width: 170, alignment: .leading); Text("\(t.fromName) → \(t.toName)"); Spacer(); Text(Fmt.date(t.date)).font(.caption).foregroundStyle(.secondary); Text(Fmt.money(t.fee)).monospacedDigit().frame(width: 90, alignment: .trailing) }
                }
            } else if tab == 7 {
                List {
                    Section("League & season records") { ForEach(w.records.list) { r in HStack { Text(r.title).fontWeight(.semibold).frame(width: 220, alignment: .leading); Text(r.text); Spacer(); Text(r.title.contains("fee") ? Fmt.money(r.value) : "\(r.value)").bold().monospacedDigit(); Text(Fmt.season(r.season)).font(.caption).foregroundStyle(.secondary) } } }
                    Section("Club records – \(w.userClubName)") {
                        let sq = w.players.dict.values.filter { $0.clubId == w.userClubId }
                        if let g = sq.max(by: { $0.career.goals < $1.career.goals }) { Text("Most goals (career): \(g.name) – \(g.career.goals)") }
                        if let a = sq.max(by: { $0.career.apps < $1.career.apps }) { Text("Most appearances: \(a.name) – \(a.career.apps)") }
                        Text("Titles: \(w.userClub.titles) • best finish: \(w.userClub.bestFinish > 99 ? "D2 \(w.userClub.bestFinish - 100)" : "\(w.userClub.bestFinish)")")
                    }
                }
            } else {
                let rows = rowsFor(w)
                List(Array(rows.enumerated()), id: \.element.id) { i, r in
                    HStack { Text("\(i + 1)").frame(width: 28).foregroundStyle(.secondary); Text(r.name).fontWeight(.semibold).frame(width: 190, alignment: .leading).onTapGesture { store.openPlayerId = r.id }; Text(r.club).foregroundStyle(.secondary); Spacer(); Text(r.sub).font(.caption).foregroundStyle(.secondary); Text(r.text).font(.callout.bold().monospacedDigit()).frame(width: 90, alignment: .trailing) }
                }
            }
        }.padding(14)
    }
    func rowsFor(_ w: World) -> [StatRow] {
        let ps = w.players.dict.values.filter { !$0.retired && ($0.clubId >= 0 || scope == 1) }
        func st(_ p: Player) -> PlayerStats { scope == 0 ? p.stats : p.career }
        func make(_ p: Player, _ v: Double, _ t: String) -> StatRow { StatRow(id: p.id, name: p.name, club: w.clubName(p.clubId), value: v, text: t, sub: "\(st(p).apps) apps") }
        let out: [StatRow]
        switch tab {
        case 0: out = ps.filter { st($0).goals > 0 }.map { make($0, Double(st($0).goals), "\(st($0).goals) goals") }
        case 1: out = ps.filter { st($0).assists > 0 }.map { make($0, Double(st($0).assists), "\(st($0).assists) assists") }
        case 2: out = ps.filter { $0.position == .GK && st($0).cleanSheets > 0 }.map { make($0, Double(st($0).cleanSheets), "\(st($0).cleanSheets) clean sheets") }
        case 3: out = ps.filter { st($0).apps >= (scope == 0 ? 5 : 20) }.map { make($0, st($0).avgRating, Fmt.dec(st($0).avgRating, 2)) }
        case 4: out = ps.filter { st($0).apps > 0 }.map { make($0, Double(st($0).apps), "\(st($0).apps)") }
        default: out = ps.filter { $0.clubId >= 0 }.map { make($0, Double($0.value), Fmt.money($0.value)) }
        }
        return Array(out.sorted { $0.value > $1.value }.prefix(40))
    }
}

struct HistoryView: View {
    @EnvironmentObject var store: GameStore
    @State private var season: Int?
    var body: some View {
        let w = store.w
        VStack(alignment: .leading, spacing: 10) {
            ScreenHeader(title: "History", subtitle: "Champions, tables, promotions and awards from every completed season")
            let ms = w.managerStats ?? ManagerStats()
            Panel(title: "Manager career – \(w.managerName)", icon: "person.text.rectangle") {
                HStack(spacing: 18) {
                    StatTile(title: "Matches", value: "\(ms.matches)"); StatTile(title: "W-D-L", value: "\(ms.wins)-\(ms.draws)-\(ms.losses)"); StatTile(title: "Win rate", value: Fmt.pct(ms.winRate))
                    StatTile(title: "Goals", value: "\(ms.goalsFor):\(ms.goalsAgainst)"); StatTile(title: "League titles", value: "\(ms.titles)", color: Theme.gold); StatTile(title: "Promotions", value: "\(ms.promotions)"); StatTile(title: "Sackings", value: "\(ms.sackings)", color: ms.sackings > 0 ? Theme.bad : .primary)
                }
            }
            if w.history.isEmpty { EmptyNote(text: "No seasons completed yet. History is recorded at the end of each season.") }
            else {
                HSplitView {
                    List(w.history.reversed(), selection: $season) { h in
                        VStack(alignment: .leading) { Text(Fmt.season(h.season)).font(.headline); Text("Champions: \(w.clubName(h.champion1))").font(.caption).foregroundStyle(.secondary) }.tag(h.season)
                    }.frame(minWidth: 220, maxWidth: 260)
                    ScrollView {
                        if let s = season ?? w.history.last?.season, let h = w.history.first(where: { $0.season == s }) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Season \(Fmt.season(h.season))").font(.title2.bold())
                                HStack(spacing: 12) {
                                    StatTile(title: "\(w.leagueName(1)) champions", value: w.clubName(h.champion1), sub: "Runners-up \(w.clubName(h.runnerUp1))").card()
                                    StatTile(title: "\(w.leagueName(2)) champions", value: w.clubName(h.champion2), sub: "Runners-up \(w.clubName(h.runnerUp2))").card()
                                    StatTile(title: "Your finish", value: "\(h.userFinish)\(BoardEngine.ordinal(h.userFinish)) in D\(h.userDivision)", sub: "Objectives \(h.userObjectivesMet)/\(h.userObjectivesTotal)").card()
                                }
                                Panel(title: "Promotion & relegation") { VStack(alignment: .leading) { Text("Promoted: " + h.promoted.map { w.clubName($0) }.joined(separator: ", ")); Text("Relegated: " + h.relegated.map { w.clubName($0) }.joined(separator: ", ")) } }
                                Panel(title: "Awards") { VStack(alignment: .leading, spacing: 3) { ForEach(h.awards) { a in HStack { Text(a.title).bold().frame(width: 210, alignment: .leading); Text("\(a.playerName) (\(a.clubName))"); Spacer(); Text(a.detail).foregroundStyle(.secondary) } }; if h.awards.isEmpty { Text("None recorded") } } }
                                HStack(alignment: .top, spacing: 12) { tableSnap(w.leagueName(1), h.table1); tableSnap(w.leagueName(2), h.table2) }
                            }.padding(14)
                        }
                    }
                }
            }
        }.padding(14)
    }
    func tableSnap(_ t: String, _ rows: [TableSnap]) -> some View {
        Panel(title: "\(t) final table") {
            VStack(spacing: 2) { ForEach(rows) { r in HStack { Text("\(r.pos)").frame(width: 24); Text(r.clubName).lineLimit(1); Spacer(); Text("\(r.won)-\(r.drawn)-\(r.lost)").font(.caption).foregroundStyle(.secondary); Text("\(r.points)").bold().frame(width: 30) }.font(.callout.monospacedDigit()) } }
        }.frame(maxWidth: .infinity)
    }
}

struct TrainingView: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        let w = store.w, c = w.userClub
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(title: "Training", subtitle: "Training facilities level \(c.trainingLevel) • coaches improve development, fitness coach speeds recovery")
                HStack(alignment: .top, spacing: 12) {
                    Panel(title: "Training schedule") {
                        VStack(alignment: .leading, spacing: 10) {
                            Picker("Focus", selection: Binding(get: { c.trainingFocus }, set: { f in store.mutate { $0.clubs[$0.userClubId]!.trainingFocus = f } })) { ForEach(TrainingFocus.allCases) { Text($0.rawValue).tag($0) } }
                            Picker("Intensity", selection: Binding(get: { c.trainingIntensity }, set: { i in store.mutate { $0.clubs[$0.userClubId]!.trainingIntensity = i } })) { Text("Light").tag(1); Text("Normal").tag(2); Text("Heavy").tag(3) }.pickerStyle(.segmented)
                            Text(["", "Lower injury risk and faster recovery, slower progress.", "A sensible balance of progress and recovery.", "Faster progress but more injuries and tired legs."][clamp(c.trainingIntensity, 1, 3)]).font(.caption).foregroundStyle(.secondary)
                            Text("Focus attributes: " + c.trainingFocus.attrs.prefix(6).map { $0.label }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Panel(title: "Coaching team") {
                        VStack(alignment: .leading, spacing: 4) { ForEach([StaffRole.assistant, .coach, .gkCoach, .fitness, .physio, .youth], id: \.rawValue) { r in HStack { Text(r.rawValue).frame(width: 200, alignment: .leading); let b = w.bestStaff(c.id, r); MeterBar(value: Double(b) / 20, color: Theme.ratingColor(b * 5)).frame(width: 100); Text("\(b)") } } }
                    }
                }
                Panel(title: "Squad development") {
                    VStack(spacing: 2) {
                        HStack { Text("Player").frame(width: 190, alignment: .leading); Text("Age").frame(width: 40); Text("OVR").frame(width: 50); Text("POT").frame(width: 50); Text("Trend").frame(width: 70); Text("Fitness").frame(width: 90); Text("Sharp").frame(width: 70); Text("Mins (mo)").frame(width: 70) }.font(.caption.bold()).foregroundStyle(.secondary)
                        ForEach(w.squad(of: c.id).filter { $0.level != .youth || $0.potential > 60 }.prefix(40)) { p in
                            HoverRow(action: { store.openPlayerId = p.id }) {
                                HStack { HStack { PosTag(pos: p.position); Text(p.name) }.frame(width: 190, alignment: .leading); Text("\(p.age(on: w.date))").frame(width: 40); RatingBadge(value: p.overall).frame(width: 50); RatingBadge(value: p.potential).frame(width: 50)
                                    Image(systemName: p.devAccum > 0.3 ? "arrow.up.right" : (p.devAccum < -0.3 ? "arrow.down.right" : "arrow.right")).foregroundStyle(p.devAccum > 0.3 ? Theme.good : (p.devAccum < -0.3 ? Theme.bad : .secondary)).frame(width: 70)
                                    MeterBar(value: p.fitness / 100, color: p.fitness > 75 ? Theme.good : Theme.warn).frame(width: 80).padding(.trailing, 10); Text("\(Int(p.sharpness))%").frame(width: 70); Text("\(p.monthMinutes)").frame(width: 70) }.font(.callout)
                            }
                        }
                    }
                }
            }.padding(14)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: GameStore
    @State private var saves = SaveManager.list()
    var body: some View {
        let w = store.w
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 2) { Text("Football Manager").font(.title3.bold()); Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")").font(.caption).foregroundStyle(.secondary) }
                }
            }
            Section("Appearance") {
                Picker("Theme", selection: $store.settings.appearance) { Text("System").tag(0); Text("Light").tag(1); Text("Dark").tag(2) }
                Picker("Currency", selection: $store.settings.currency) { ForEach(Currency.allCases) { Text($0.rawValue + " " + String(describing: $0).uppercased()).tag($0) } }
                Picker("Date format", selection: $store.settings.dateFormat) { ForEach(DateFormatStyle.allCases) { Text($0.rawValue).tag($0) } }
            }
            Section("Match") {
                Toggle("Sound effects", isOn: $store.settings.sound)
                HStack { Text("Match simulation speed"); Slider(value: $store.settings.simSpeed, in: 0.03...1.0); Text(store.settings.simSpeed < 0.15 ? "Fast" : (store.settings.simSpeed < 0.5 ? "Normal" : "Slow")).frame(width: 50) }
                HStack { Text("Commentary pace (pause after key events)"); Slider(value: $store.settings.commentarySpeed, in: 0...3); Text(String(format: "%.1fx", store.settings.commentarySpeed)).frame(width: 50) }
            }
            Section("Game") {
                Picker("Difficulty", selection: Binding(get: { w.difficulty }, set: { d in store.mutate { $0.difficulty = d } })) { ForEach(Difficulty.allCases) { Text($0.rawValue).tag($0) } }
                Picker("Simulation detail", selection: Binding(get: { w.simDetail }, set: { d in store.mutate { $0.simDetail = d } })) { ForEach(SimDetail.allCases) { Text($0.rawValue).tag($0) } }
                Text(w.simDetail.blurb).font(.caption).foregroundStyle(.secondary)
                Picker("Autosave", selection: $store.settings.autosaveDays) { Text("Off").tag(0); Text("Every 3 days").tag(3); Text("Weekly").tag(7); Text("Monthly").tag(30) }
            }
            AssetsSection()
            Section("Career saves") {
                HStack { Button("Save now") { store.save(auto: false); saves = SaveManager.list() }; Button("Save as new career copy") {
                    var copy = w; copy.careerId = UUID().uuidString; copy.careerName = w.careerName + " (copy)"
                    do { try SaveManager.save(copy, auto: false); saves = SaveManager.list(); store.say("Copy saved.") } catch { store.saveError = error.localizedDescription } }
                    Button("Save & quit to menu") { store.quitToMenu() }
                    if let d = store.lastSaved { Text("Last saved \(d.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(.secondary) } }
                ForEach(saves.prefix(8)) { s in HStack { Text("\(s.careerName) – \(s.clubName), \(Fmt.season(s.season))\(s.isAuto ? " (auto)" : "")"); Spacer(); Text(s.savedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary) } }
            }
        }.formStyle(.grouped).padding(8)
    }
}


/// Settings section for downloading real player portraits and club crests.
struct AssetsSection: View {
    @ObservedObject var dl = AssetDownloader.shared
    var body: some View {
        let c = dl.coverage
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Player photos: \(Fmt.grouped(c.photos)) of \(Fmt.grouped(c.photoTotal))")
                    Text("Club crests: \(Fmt.grouped(c.crests)) of \(Fmt.grouped(c.crestTotal))")
                }
                Spacer()
                if dl.running { Button("Stop") { dl.cancel() } }
                else { Button(c.photos >= c.photoTotal && c.crests >= c.crestTotal && c.photoTotal > 0 ? "Check again" : "Download missing") { dl.start() }.buttonStyle(.borderedProminent).tint(Theme.accent) }
            }
            if dl.running {
                ProgressView(value: Double(dl.done), total: Double(max(1, dl.total))) {
                    Text(dl.total == 0 ? "Preparing…" : "\(Fmt.grouped(dl.done)) of \(Fmt.grouped(dl.total)) downloaded\(dl.failed > 0 ? " (\(dl.failed) unavailable)" : "")").font(.caption)
                }
            } else if dl.total > 0 {
                Text("Last run: \(Fmt.grouped(dl.done - dl.failed)) downloaded\(dl.failed > 0 ? ", \(dl.failed) unavailable" : "").").font(.caption).foregroundStyle(.secondary)
            }
        } header: { Text("Photos & crests") } footer: {
            Text("Real-clubs mode shows Transfermarkt portraits and crests when they are on this Mac (about 250 MB for everyone, best-rated players first). You can keep playing while it downloads. Private use only.").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { dl.refreshCoverage() }
    }
}

enum KeyDates {
    static func upcoming(_ w: World) -> [(GameDate, String, String)] {
        var out: [(GameDate, String, String)] = []
        let y = w.date.year
        if let f = w.nextUserFixture() { out.append((f.date, "Next match v \(w.clubShort(f.home == w.userClubId ? f.away : f.home))", "sportscourt")) }
        // transfer windows
        for (open, close, name) in [(GameDate(y, 1, 1), GameDate(y, 1, 31), "January"), (GameDate(y, 7, 1), GameDate(y, 8, 31), "Summer"), (GameDate(y + 1, 1, 1), GameDate(y + 1, 1, 31), "January")] {
            if open >= w.date { out.append((open, "\(name) transfer window opens", "arrow.left.arrow.right")) }
            if close >= w.date && open <= w.date.adding(days: 365) { out.append((close, "\(name) window closes", "clock.badge.exclamationmark")) }
        }
        let last = SeasonEngine.lastLeagueDate(w)
        if last >= w.date { out.append((last, "Final league matchday", "flag.checkered")) }
        let awards = GameDate(last.year, 5, 25); if awards >= w.date { out.append((awards, "Season awards ceremony", "trophy")) }
        let end = GameDate(w.date.month >= 7 ? y + 1 : y, 6, 30); out.append((end, "Contracts expire • season ends", "doc.text"))
        out.append((GameDate(w.date.month >= 7 ? y + 1 : y, 7, 1), "Youth intake & new season", "graduationcap"))
        let expiring = w.squad(of: w.userClubId).filter { $0.contractEnd <= w.season + 1 }.count
        if expiring > 0 { out.append((end, "\(expiring) of your players out of contract", "exclamationmark.triangle")) }
        for d in w.deals.filter({ $0.clubId == w.userClubId && $0.end.day - w.date.day < 150 }).prefix(2) { out.append((d.renewalDate > w.date ? d.renewalDate : d.end, "Renew \(d.sponsor)", "signature")) }
        return Array(out.filter { $0.0 >= w.date }.sorted { $0.0 < $1.0 }.prefix(9))
    }
}
