import SwiftUI

/// Title-screen button that stays readable on the dark pitch background, focused window or not.
struct MenuButtonStyle: ButtonStyle {
    var prominent: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 240).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 9).fill(prominent ? Theme.accent : Color.white.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(prominent ? 0 : 0.25)))
            .opacity(configuration.isPressed ? 0.75 : 1).contentShape(Rectangle())
    }
}

struct MainMenuView: View {
    @EnvironmentObject var store: GameStore
    @State private var mode = 0   // 0 menu, 1 new, 2 load
    @State private var showAssets = false
    var body: some View {
        switch mode {
        case 1: NewCareerView(back: { mode = 0 })
        case 2: LoadGameView(back: { mode = 0 })
        default:
            ZStack {
                LinearGradient(colors: [Color(red: 0.05, green: 0.22, blue: 0.15), Color(red: 0.03, green: 0.10, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
                VStack(spacing: 22) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(width: 128, height: 128).shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                    Text("FOOTBALL MANAGER").font(.system(size: 38, weight: .heavy)).tracking(4).foregroundStyle(.white)
                    Text("Build a club. Win the league.").foregroundStyle(.white.opacity(0.65))
                    let saves = SaveManager.list()
                    VStack(spacing: 10) {
                        if let last = saves.first {
                            Button { store.load(last) } label: {
                                VStack(spacing: 2) {
                                    Label("Continue", systemImage: "play.fill")
                                    Text("\(last.clubName) • \(Fmt.date(last.date))").font(.caption).opacity(0.8)
                                }
                            }.buttonStyle(MenuButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                        }
                        Button { mode = 1 } label: { Label("New Career", systemImage: "plus.circle.fill") }.buttonStyle(MenuButtonStyle(prominent: saves.isEmpty))
                        Button { mode = 2 } label: { Label("Load Career", systemImage: "folder.fill") }.buttonStyle(MenuButtonStyle(prominent: false))
                            .disabled(saves.isEmpty).opacity(saves.isEmpty ? 0.4 : 1)
                        Button { showAssets = true } label: { Label("Photos & crests", systemImage: "photo.on.rectangle") }.buttonStyle(MenuButtonStyle(prominent: false))
                    }.padding(.top, 14)
                }
            }
            .sheet(isPresented: $showAssets) {
                VStack(alignment: .trailing) {
                    Form { AssetsSection() }.formStyle(.grouped)
                    Button("Done") { showAssets = false }.keyboardShortcut(.defaultAction).padding()
                }.frame(width: 520, height: 300)
            }
        }
    }
}

struct LoadGameView: View {
    @EnvironmentObject var store: GameStore
    var back: () -> Void
    @State private var saves = SaveManager.list()
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Button("← Back", action: back); Spacer() }
            ScreenHeader(title: "Load Career", subtitle: "Choose a manual save or autosave. Loading restores the exact saved state.")
            if saves.isEmpty { EmptyNote(text: "No saved careers yet.") }
            List(saves) { s in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack { Text(s.careerName).font(.headline); if s.isAuto { Pill(text: "AUTOSAVE", color: Theme.warn) } }
                        Text("\(s.managerName) – \(s.clubName) – Division \(s.division), \(s.position)\(BoardEngine.ordinal(s.position))").font(.callout)
                        Text("Season \(Fmt.season(s.season)) • \(Fmt.date(s.date)) • saved \(s.savedAt.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Load") { store.load(s) }.buttonStyle(.borderedProminent).tint(Theme.accent)
                    Button(role: .destructive) { SaveManager.delete(id: s.id); saves = SaveManager.list() } label: { Image(systemName: "trash") }
                }.padding(.vertical, 4)
            }
        }.padding(24)
    }
}

struct NewCareerView: View {
    @EnvironmentObject var store: GameStore
    var back: () -> Void
    @State private var careerName = "My Career"
    @State private var manager = "Alex Morgan"
    @State private var season = 2026
    @State private var perDiv = 16
    @State private var difficulty = Difficulty.normal
    @State private var seed: UInt64 = UInt64.random(in: 1...999_999)
    @State private var preview: World?
    @State private var generating = false
    @State private var selected: Int?
    @State private var sortKey = 0
    @State private var realMode = RealWorld.load() != nil
    @State private var country = "England"

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Button("← Back", action: back)
                ScreenHeader(title: "New Career")
                Form {
                    TextField("Career name", text: $careerName)
                    TextField("Manager name", text: $manager)
                    Toggle("Real clubs & players (2026/27 squads)", isOn: $realMode).onChange(of: realMode) { _, _ in regenerate() }
                    if realMode { Picker("League", selection: $country) { ForEach(RealWorld.countries, id: \.self) { Text("\(RealWorld.leagueName($0, 1)) + \(RealWorld.leagueName($0, 2))").tag($0) } }.onChange(of: country) { _, _ in regenerate() } }
                    if !realMode {
                        Picker("Starting season", selection: $season) { ForEach(2024...2032, id: \.self) { Text(Fmt.season($0)).tag($0) } }
                        Stepper("Clubs per division: \(perDiv)", value: $perDiv, in: 8...20, step: 2)
                    }
                    Picker("Difficulty", selection: $difficulty) { ForEach(Difficulty.allCases) { Text($0.rawValue).tag($0) } }
                    HStack { Text("World seed \(String(seed))").font(.caption).foregroundStyle(.secondary); Spacer(); Button("Re-roll") { seed = UInt64.random(in: 1...999_999); regenerate() } }
                    Button("Generate World") { regenerate() }
                }.formStyle(.grouped).frame(width: 330)
                Spacer()
            }.padding(18)
            Divider()
            if generating { ProgressView("Generating football world…").frame(maxWidth: .infinity, maxHeight: .infinity) }
            else if let w = preview {
                clubList(w)
                Divider()
                detail(w).frame(width: 380)
            } else { Color.clear.frame(maxWidth: .infinity) }
        }.onAppear { if preview == nil { regenerate() } }
    }

    func regenerate() {
        generating = true; selected = nil
        let (cn, mn, s, p, d, sd, real, ctry) = (careerName, manager, season, perDiv, difficulty, seed, realMode, country)
        Task.detached(priority: .userInitiated) {
            let w = (real ? RealWorld.newWorld(careerName: cn, managerName: mn, difficulty: d, seed: sd, country: ctry) : nil) ?? WorldGenerator.newWorld(careerName: cn, managerName: mn, startSeason: s, clubsPerDivision: p, difficulty: d, seed: sd)
            await MainActor.run { preview = w; generating = false }
        }
    }

    func clubList(_ w: World) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach([1, 2], id: \.self) { d in
                    Panel(title: w.leagueName(d), icon: "trophy") {
                        VStack(spacing: 0) {
                            HStack { Text("Club").frame(maxWidth: .infinity, alignment: .leading); Text("Reputation").frame(width: 110); Text("Squad").frame(width: 44); Text("Stadium").frame(width: 60) }
                                .font(.caption.bold()).foregroundStyle(.secondary).padding(.horizontal, 6)
                            ForEach(w.clubs.all.filter { $0.division == d }.sorted { $0.reputation > $1.reputation }) { c in
                                HoverRow(action: { selected = c.id }) {
                                    HStack {
                                        CrestView(club: c, size: 22)
                                        Text(c.name).fontWeight(selected == c.id ? .bold : .regular).frame(maxWidth: .infinity, alignment: .leading)
                                        MeterBar(value: Double(c.reputation) / 100, color: Theme.gold).frame(width: 100)
                                        RatingBadge(value: w.teamRating(c.id)).frame(width: 44)
                                        Text(Fmt.grouped(c.capacity)).font(.caption.monospacedDigit()).frame(width: 60)
                                    }
                                }.background(selected == c.id ? Theme.accent.opacity(0.18) : .clear)
                            }
                        }
                    }
                }
            }.padding(16)
        }.frame(maxWidth: .infinity)
    }

    func detail(_ w: World) -> some View {
        ScrollView {
            if let id = selected, let c = w.clubs[id] {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        CrestView(club: c, size: 56)
                        VStack(alignment: .leading) { Text(c.name).font(.title2.bold()); Text("\(c.city) • founded \(String(c.founded))").foregroundStyle(.secondary) }
                    }
                    Text(c.identity).font(.callout).foregroundStyle(.secondary)
                    Panel(title: "Overview") {
                        VStack(spacing: 10) {
                            HStack { StatTile(title: "Reputation", value: "\(c.reputation)"); StatTile(title: "Squad rating", value: "\(w.teamRating(id))"); StatTile(title: "Fanbase", value: Fmt.grouped(c.fanbase)) }
                            HStack { StatTile(title: "Bank balance", value: Fmt.money(c.balance), color: c.balance < 0 ? Theme.bad : .primary); StatTile(title: "Transfer budget", value: Fmt.money(c.transferBudget)); StatTile(title: "Wage budget", value: Fmt.money(c.wageBudget) + "/w") }
                            HStack { StatTile(title: "Stadium", value: c.stadiumName, sub: "Capacity \(Fmt.grouped(c.capacity))"); StatTile(title: "Debt", value: Fmt.money(c.debt)); StatTile(title: "Style", value: c.style.rawValue) }
                        }
                    }
                    Panel(title: "Board expectations") {
                        let rank = BoardEngine.expectedRank(w, id)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Owner: \(c.board.ownerName)").font(.callout)
                            Text(expectation(w, c, rank)).font(.callout.weight(.semibold))
                            Text("Predicted finish: \(rank)\(BoardEngine.ordinal(rank)) of \(w.size(of: c.division))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Panel(title: "Key players") {
                        VStack(spacing: 4) {
                            ForEach(w.squad(of: id).prefix(6)) { p in HStack { PosTag(pos: p.position); Text(p.name); Spacer(); Text("\(p.age(on: w.date))").foregroundStyle(.secondary); RatingBadge(value: p.overall) } }
                        }
                    }
                    Button { store.start(world: w, clubId: id) } label: { Text("Take charge of \(c.name)").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.large).tint(Theme.accent)
                }.padding(16)
            } else { EmptyNote(text: "Select a club to see its finances, squad, stadium and board expectations.") }
        }
    }

    func expectation(_ w: World, _ c: Club, _ rank: Int) -> String {
        let n = w.size(of: c.division)
        if c.division == 1 { return rank == 1 ? "Win the league" : (rank > n - 4 ? "Avoid relegation" : "Finish in the top \(max(2, rank))") }
        return rank <= BoardEngine.promotionSlots(n) ? "Win promotion" : "Finish in the top \(rank)"
    }
}

struct GameShell: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        let w = store.w
        NavigationSplitView {
            List(SidebarItem.allCases, selection: Binding(get: { store.selection }, set: { store.selection = $0 ?? .home })) { item in
                HStack {
                    Label(item.rawValue, systemImage: item.icon)
                    Spacer()
                    if item == .inbox, Inbox.unreadCount(w) > 0 { Text("\(Inbox.unreadCount(w))").font(.caption2.bold()).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 1).background(Theme.bad).clipShape(Capsule()) }
                }.tag(item)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 0) { Text("FOOTBALL").font(.system(size: 11, weight: .heavy)).tracking(2); Text("MANAGER").font(.system(size: 11, weight: .heavy)).tracking(2).foregroundStyle(Theme.accent) }
                    Spacer()
                }.padding(.horizontal, 12).padding(.vertical, 8)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 230)
        } detail: {
            VStack(spacing: 0) {
                TopBar()
                Divider()
                Group {
                    switch store.selection {
                    case .home: HomeView()
                    case .inbox: InboxView()
                    case .squad: SquadView()
                    case .tactics: TacticsView()
                    case .transfers: TransfersView()
                    case .training: TrainingView()
                    case .staff: StaffView()
                    case .competitions: CompetitionsView()
                    case .fixtures: FixturesView()
                    case .finances: FinancesView()
                    case .sponsorships: SponsorshipsView()
                    case .club: ClubView()
                    case .scouting: ScoutingView()
                    case .statistics: StatisticsView()
                    case .history: HistoryView()
                    case .settings: SettingsView()
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .overlay {
            // The match takes the whole window, so nothing is clipped however small the window is.
            if let lm = store.liveMatch {
                MatchFlowView(match: lm).environmentObject(store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.liveMatch == nil)
        .sheet(isPresented: Binding(get: { store.openPlayerId != nil }, set: { if !$0 { store.openPlayerId = nil } })) {
            if let id = store.openPlayerId { PlayerDetailView(playerId: id).environmentObject(store).frame(minWidth: 760, minHeight: 600) }
        }
        .sheet(isPresented: Binding(get: { store.world?.phase == .dismissed }, set: { _ in })) { DismissedView().environmentObject(store).interactiveDismissDisabled() }
    }
}

struct TopBar: View {
    @EnvironmentObject var store: GameStore
    @State private var showDate = false
    @State private var target = Date()
    var body: some View {
        let w = store.w
        let c = w.userClub
        let next = w.nextUserFixture()
        HStack(spacing: 14) {
            CrestView(club: c, size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.name).font(.system(size: 13, weight: .bold))
                Text("\(w.managerName) • \(w.seasonLabel())").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Divider().frame(height: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(Fmt.dateWithDay(w.date)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                Text(w.nextWindowText).font(.system(size: 10)).foregroundStyle(w.transferWindowOpen ? Theme.good : .secondary)
            }
            if let f = next {
                Divider().frame(height: 26)
                let opp = f.home == c.id ? f.away : f.home
                VStack(alignment: .leading, spacing: 0) {
                    Text("Next: \(f.home == c.id ? "v" : "@") \(w.clubShort(opp))").font(.system(size: 12, weight: .semibold))
                    Text((f.isFriendly ? "Friendly" : (f.isCup ? w.leagueName(f.division) : "Round \(f.round)")) + (w.isDerby(f.home, f.away) ? " • DERBY" : "") + " • \(Fmt.date(f.date))").font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if store.isAdvancing { ProgressView().controlSize(.small); Button("Pause") { store.pause() }.keyboardShortcut(".", modifiers: .command) }
            Button { store.advanceOneDay() } label: { Label("1 Day", systemImage: "forward.frame") }.disabled(store.isAdvancing)
            Button { showDate = true } label: { Label("Go to…", systemImage: "calendar") }.disabled(store.isAdvancing)
                .popover(isPresented: $showDate) {
                    VStack {
                        DatePicker("Advance to", selection: $target, in: w.date.adding(days: 1).asDate..., displayedComponents: .date).datePickerStyle(.graphical).frame(width: 260)
                        Button("Advance") { showDate = false; store.advance(to: GameDate(date: target)) }.buttonStyle(.borderedProminent)
                    }.padding()
                }
            Button { store.continueToNextMatch() } label: { Label(w.todaysUserFixture() != nil ? "Play Match" : "Continue", systemImage: "play.fill") }
                .buttonStyle(.borderedProminent).tint(Theme.accent).disabled(store.isAdvancing)
            Button { store.save(auto: false) } label: { Image(systemName: "square.and.arrow.down") }.help("Save (⌘S)")
            Menu { Button("Save & Quit to Menu") { store.quitToMenu() } } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).frame(width: 30)
        }.padding(.horizontal, 14).padding(.vertical, 8).background(Theme.bg)
    }
}

struct DismissedView: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        let w = store.w
        VStack(alignment: .leading, spacing: 14) {
            Text("You have been dismissed").font(.title.bold()).foregroundStyle(Theme.bad)
            Text("The board of \(w.userClubName) have relieved you of your duties. Choose a new club to continue your career.").foregroundStyle(.secondary)
            ForEach(w.dismissalOffers, id: \.self) { id in
                if let c = w.clubs[id] {
                    HStack { CrestView(club: c, size: 30); VStack(alignment: .leading) { Text(c.name).font(.headline); Text("\(w.leagueName(c.division)) • reputation \(c.reputation) • squad \(w.teamRating(id))").font(.caption).foregroundStyle(.secondary) }
                        Spacer(); Button("Accept job") { store.mutate { BoardEngine.acceptJob(&$0, clubId: id) } }.buttonStyle(.borderedProminent) }.card()
                }
            }
        }.padding(24).frame(width: 560)
    }
}
