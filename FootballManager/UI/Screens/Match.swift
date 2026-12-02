import SwiftUI

@MainActor
final class LiveMatch: ObservableObject {
    enum Phase { case preview, live, halftime, fulltime }
    var engine: MatchEngine
    let fixture: Fixture
    let userIsHome: Bool
    unowned let store: GameStore
    @Published var phase: Phase = .preview
    @Published var tick = 0 { didSet { tickStamp = Date.timeIntervalSinceReferenceDate } }
    var tickStamp = Date.timeIntervalSinceReferenceDate
    @Published var paused = false
    @Published var autoSubs = false
    @Published var fast = false
    @Published var talkResult: String?
    @Published var pressResult: String?
    var press: PressChoice?
    private var task: Task<Void, Never>?

    init(engine: MatchEngine, fixture: Fixture, userIsHome: Bool, store: GameStore) {
        self.engine = engine; self.fixture = fixture; self.userIsHome = userIsHome; self.store = store
    }
    var userTeam: MatchTeam { userIsHome ? engine.home : engine.away }
    var oppTeam: MatchTeam { userIsHome ? engine.away : engine.home }

    func rebuild() {
        guard var w = store.world else { return }
        let e = MatchService.makeEngine(&w, fixture: fixture, commentary: true)
        store.world = w
        engine = e; tick += 1
    }

    func kickOff() {
        phase = .live; paused = false
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            while !self.engine.finished && !Task.isCancelled {
                if self.paused { try? await Task.sleep(nanoseconds: 120_000_000); continue }
                let before = self.engine.events.count
                self.engine.autoManage(isHome: !self.userIsHome)
                if self.autoSubs { self.engine.autoManage(isHome: self.userIsHome) }
                self.engine.step()
                self.tick += 1
                var extra = 0.0
                for e in self.engine.events[before...] {
                    if e.type == .goal || e.type == .penaltyGoal { self.store.beep(e.home == self.userIsHome ? "Glass" : "Basso"); extra = max(extra, 1.0) }
                    if e.type == .red { extra = max(extra, 0.7) }
                }
                if self.engine.minute == self.engine.firstHalfEnd && !self.engine.finished { self.phase = .halftime; self.paused = true }
                if !self.fast {
                    let base = self.store.settings.simSpeed + extra * self.store.settings.commentarySpeed * 0.6
                    try? await Task.sleep(nanoseconds: UInt64(max(0.005, base) * 1_000_000_000))
                } else if self.engine.minute % 6 == 0 { await Task.yield() }
            }
            if self.engine.finished { self.phase = .fulltime; self.store.beep("Pop") }
        }
    }
    func resume() { phase = .live; paused = false }
    func teamTalk(_ t: TeamTalk) {
        guard talkResult == nil else { return }
        let w = store.w
        let favourite = w.teamRating(userTeam.clubId) >= w.teamRating(oppTeam.clubId)
        var delta = 0.0
        var reply = ""
        switch t {
        case .calm: delta = favourite ? 2 : 1; reply = "The players look composed."
        case .motivate: delta = engine.rng.range(1, 5); reply = "The dressing room is fired up."
        case .demand: delta = favourite ? engine.rng.range(-1, 4) : engine.rng.range(-4, 3); reply = delta > 0 ? "They respond to the challenge." : "Some players look tense."
        case .relax: delta = favourite ? -1 : 3; reply = favourite ? "A few players seem a little too relaxed." : "The pressure is off – they look loose."
        case .aggressive: delta = engine.rng.range(-3, 3); reply = delta > 0 ? "Real fire in their eyes." : "It rattled a few nerves."
        }
        for p in userTeam.pitch { engine.modify(userIsHome, p.id) { $0.morale = clamp($0.morale + delta * 2, 20, 100) } }
        engine.invalidate()
        talkResult = reply
    }
    func skipToEnd() { fast = true; if phase == .halftime { resume() } else if phase == .preview { kickOff() } else { paused = false } }
    func setTactics(_ f: (inout Tactics) -> Void) {
        var t = userTeam.tactics; f(&t); engine.setTactics(userIsHome, t); tick += 1
    }
    func substitute(out: Int, benchIndex: Int) -> Bool {
        let ok = engine.substitute(isHome: userIsHome, outId: out, benchIndex: benchIndex); tick += 1; return ok
    }
    deinit { task?.cancel() }
}

struct MatchFlowView: View {
    @EnvironmentObject var store: GameStore
    @ObservedObject var match: LiveMatch
    @State private var showTactics = false
    @State private var outId: Int?
    @State private var expanded = false
    var body: some View {
        let e = match.engine
        VStack(spacing: 0) {
            scoreboard(e)
            Divider()
            switch match.phase {
            case .preview: preview
            case .live, .halftime: live
            case .fulltime: fulltime
            }
        }
        .sheet(isPresented: $showTactics, onDismiss: { match.rebuild() }) {
            VStack { HStack { Text("Match tactics & lineup").font(.title2.bold()); Spacer(); Button("Done") { showTactics = false }.buttonStyle(.borderedProminent) }.padding(); TacticsEditor().environmentObject(store).padding(.horizontal) }.frame(minWidth: 1000, minHeight: 620)
        }
    }

    func scoreboard(_ e: MatchEngine) -> some View {
        let w = store.w
        let hc = w.club(e.home.clubId), ac = w.club(e.away.clubId)
        return HStack(spacing: 20) {
            CrestView(club: hc, size: 48); Text(e.home.name).font(.title3.bold()).frame(width: 190, alignment: .leading)
            VStack(spacing: 0) {
                Text("\(e.hg)  -  \(e.ag)").font(.system(size: 40, weight: .heavy).monospacedDigit())
                Text(match.phase == .preview ? "Kick-off \(Fmt.date(w.date))" : (match.phase == .fulltime ? "FULL TIME" : (match.phase == .halftime ? "HALF TIME" : e.label(max(e.minute, 1))))).font(.system(size: 13, weight: .bold)).foregroundStyle(match.phase == .live ? Theme.accent : .secondary)
            }.frame(width: 160)
            Text(e.away.name).font(.title3.bold()).frame(width: 190, alignment: .trailing); CrestView(club: ac, size: 48)
            Spacer()
            VStack(alignment: .trailing) { Text(fixture.isFriendly ? "Friendly" : (fixture.isCup ? "\(match.store.w.leagueName(9)) • \(CupEngine.roundName(fixture.round, total: match.store.w.cup?.totalRounds ?? 1))" : "\(match.store.w.leagueName(fixture.division)) • Round \(fixture.round)") + (match.store.w.isDerby(fixture.home, fixture.away) ? " • DERBY" : "")).font(.caption).foregroundStyle(.secondary); Text("\(hc.stadiumName) • \(Fmt.grouped(e.attendance))").font(.caption).foregroundStyle(.secondary) }
        }.padding(.horizontal, 20).padding(.vertical, 10).background(Theme.panel)
    }
    var fixture: Fixture { match.fixture }

    // MARK: preview
    var preview: some View {
        let w = store.w
        let e = match.engine
        return ScrollView {
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 14) { lineup(e.home, w); lineup(e.away, w) }
                let uid = w.userClubId
                let opp = fixture.home == uid ? fixture.away : fixture.home
                Panel(title: "Match preview") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Squad strength: \(w.teamRating(uid)) vs \(w.teamRating(opp)) • opposition form: \(w.club(opp).form.isEmpty ? "no games yet" : w.club(opp).form.suffix(5).joined(separator: " ")) • managed by \(w.club(opp).manager.name); they usually play \(w.club(opp).manager.preferredFormation.rawValue).")
                        if let t = w.club(uid).lineup.compactMap({ w.players[$0] }).first(where: { !$0.isAvailable(w.date) }) { Text("⚠︎ \(t.name) is not available – lineup was adjusted automatically.").foregroundStyle(Theme.warn) }
                        Text("Assistant: \(e.home.chemistry > 70 || e.away.chemistry > 70 ? "Our team spirit is good." : "We're still gelling as a unit.")").foregroundStyle(.secondary)
                    }
                }
                Panel(title: "Team talk") { HStack { if let r = match.talkResult { Text(r).foregroundStyle(Theme.accent) } else { ForEach(TeamTalk.allCases) { t in Button(t.rawValue) { match.teamTalk(t) } } }; Spacer() } }
                HStack { Button("Edit tactics & lineup") { showTactics = true }; Spacer()
                    Button("Quick simulate") { store.quickSim(fixture.id) }
                    Button("Start match") { match.kickOff() }.buttonStyle(.borderedProminent).tint(Theme.accent).keyboardShortcut(.defaultAction) }
            }.padding(18)
        }
    }

    func lineup(_ t: MatchTeam, _ w: World) -> some View {
        Panel(title: "\(t.name) • \(t.tactics.formation.rawValue)") {
            VStack(spacing: 2) {
                ForEach(t.pitch) { p in HStack { PosTag(pos: p.slotPos); Text(p.name); Spacer(); Text("\(Int(p.energy))%").font(.caption).foregroundStyle(.secondary); RatingBadge(value: p.overall) } }
                Divider()
                Text("Bench: " + t.bench.map { $0.name }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity)
    }

    // MARK: live
    var live: some View {
        let e = match.engine
        _ = match.tick
        if expanded {
            return AnyView(VStack(spacing: 0) {
                MatchVisualPanel(match: match, expanded: $expanded).padding(10)
                HStack { Button(match.paused && match.phase == .live ? "Resume" : "Pause") { if match.phase == .live { match.paused.toggle() } }.disabled(match.phase == .halftime)
                    Button("Skip to end") { match.skipToEnd() }
                    if match.phase == .halftime { Button("Start second half") { match.resume() }.buttonStyle(.borderedProminent) }
                    Spacer(); if let l = e.events.last { Text("\(l.label) \(l.text)").font(.callout).lineLimit(1) } }.padding(10).background(Theme.panel)
            })
        }
        return AnyView(HStack(spacing: 0) {
            VStack(spacing: 0) {
                MatchVisualPanel(match: match, expanded: $expanded).frame(height: 300).padding(8)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(e.events) { ev in commentaryRow(ev).id(ev.id) }
                        }.padding(12)
                    }.onChange(of: e.events.count) { _, _ in if let last = e.events.last { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(last.id, anchor: .bottom) } } }
                }
                if match.phase == .halftime {
                    VStack(spacing: 8) {
                        Text("Half-time team talk").font(.headline)
                        Text("Review the stats, make substitutions or change tactics, then start the second half.").font(.callout).foregroundStyle(.secondary)
                        Button("Start second half") { match.resume() }.buttonStyle(.borderedProminent).tint(Theme.accent)
                    }.padding().frame(maxWidth: .infinity).background(Theme.gold.opacity(0.15))
                }
                HStack {
                    Button(match.paused && match.phase == .live ? "Resume" : "Pause") { if match.phase == .live { match.paused.toggle() } }.disabled(match.phase == .halftime).keyboardShortcut(.space, modifiers: [])
                    Button("Skip to end") { match.skipToEnd() }
                    Toggle("Assistant manages subs", isOn: $match.autoSubs)
                    Spacer()
                    Text("Speed").font(.caption); Slider(value: Binding(get: { 1.02 - store.settings.simSpeed }, set: { store.settings.simSpeed = 1.02 - $0 }), in: 0.02...0.99).frame(width: 120)
                }.padding(10).background(Theme.panel)
            }.frame(minWidth: 420)
            Divider()
            statsPanel(e).frame(width: 300)
            Divider()
            controls(e).frame(width: 330)
        })
    }

    func commentaryRow(_ ev: MatchEvent) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(ev.label).font(.caption.monospacedDigit().bold()).foregroundStyle(.secondary).frame(width: 46, alignment: .trailing)
            Image(systemName: ev.type.icon).foregroundStyle(ev.type == .yellow ? .yellow : (ev.type == .red ? Theme.bad : (ev.type.isKey ? Theme.accent : .secondary))).frame(width: 16)
            Text(ev.text).font(.callout.weight(ev.type.isKey ? .bold : .regular)).foregroundStyle(ev.home == match.userIsHome || ev.playerId < 0 ? Color.primary : Color.primary.opacity(0.8))
            Spacer(minLength: 0)
        }.padding(.vertical, 1).padding(.horizontal, 4).background(ev.type.isKey ? Theme.accent.opacity(0.1) : .clear).clipShape(RoundedRectangle(cornerRadius: 4))
    }

    func statsPanel(_ e: MatchEngine) -> some View {
        let tot = max(e.homePoss + e.awayPoss, 1)
        let hp = e.homePoss / tot * 100
        return ScrollView {
            VStack(spacing: 10) {
                statBar("Possession", hp, 100 - hp, pct: true)
                statBar("Shots", Double(e.home.stats.shots), Double(e.away.stats.shots))
                statBar("On target", Double(e.home.stats.onTarget), Double(e.away.stats.onTarget))
                statBar("xG", e.home.stats.xg, e.away.stats.xg, dec: true)
                statBar("Corners", Double(e.home.stats.corners), Double(e.away.stats.corners))
                statBar("Fouls", Double(e.home.stats.fouls), Double(e.away.stats.fouls))
                statBar("Offsides", Double(e.home.stats.offsides), Double(e.away.stats.offsides))
                statBar("Yellow cards", Double(e.home.stats.yellow), Double(e.away.stats.yellow))
                statBar("Red cards", Double(e.home.stats.red), Double(e.away.stats.red))
                statBar("Pass accuracy", e.home.stats.passAccuracy * 100, e.away.stats.passAccuracy * 100, pct: true)
            }.padding(14)
        }
    }

    func statBar(_ title: String, _ a: Double, _ b: Double, pct: Bool = false, dec: Bool = false) -> some View {
        func f(_ v: Double) -> String { pct ? "\(Int(v))%" : (dec ? Fmt.dec(v, 2) : "\(Int(v))") }
        return VStack(spacing: 3) {
            HStack { Text(f(a)).font(.callout.bold().monospacedDigit()); Spacer(); Text(title).font(.caption).foregroundStyle(.secondary); Spacer(); Text(f(b)).font(.callout.bold().monospacedDigit()) }
            GeometryReader { g in HStack(spacing: 2) {
                Rectangle().fill(Theme.accent).frame(width: g.size.width * CGFloat(a / max(a + b, 0.0001)))
                Rectangle().fill(Theme.gold) } }.frame(height: 5).clipShape(Capsule())
        }
    }

    func controls(_ e: MatchEngine) -> some View {
        let t = match.userTeam
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Panel(title: "Tactics") {
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("Mentality", selection: Binding(get: { t.tactics.mentality }, set: { m in match.setTactics { $0.mentality = m } })) { ForEach(Mentality.allCases) { Text($0.label).tag($0) } }
                        qslider("Pressing", t.tactics.pressing) { v in match.setTactics { $0.pressing = v } }
                        qslider("Tempo", t.tactics.tempo) { v in match.setTactics { $0.tempo = v } }
                        qslider("Def. line", t.tactics.defensiveLine) { v in match.setTactics { $0.defensiveLine = v } }
                        qslider("Width", t.tactics.width) { v in match.setTactics { $0.width = v } }
                        HStack { ForEach(PlayStyle.allCases) { s in Button(s.rawValue.replacingOccurrences(of: "-Attack", with: "")) { match.setTactics { $0.applyStyle(s) } }.controlSize(.mini) } }.lineLimit(1)
                    }
                }
                Panel(title: "Substitutions (\(5 - t.subsUsed) left)") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("1. Select player to take off").font(.caption).foregroundStyle(.secondary)
                        ForEach(t.pitch) { p in
                            HStack { PosTag(pos: p.slotPos); Text(p.name).font(.callout); if p.yellow > 0 { Image(systemName: "square.fill").foregroundStyle(.yellow).font(.caption) }; Spacer()
                                MeterBar(value: p.energy / 100, color: p.energy > 65 ? Theme.good : (p.energy > 45 ? Theme.warn : Theme.bad)).frame(width: 50); Text("\(Int(p.energy))").font(.caption.monospacedDigit()).frame(width: 26) }
                                .padding(3).background(outId == p.id ? Theme.warn.opacity(0.25) : .clear).clipShape(RoundedRectangle(cornerRadius: 3)).contentShape(Rectangle()).onTapGesture { outId = p.id }
                        }
                        Text("2. Choose replacement").font(.caption).foregroundStyle(.secondary)
                        ForEach(Array(t.bench.enumerated()), id: \.element.id) { i, p in
                            HStack { PosTag(pos: p.natural); Text(p.name).font(.callout); Spacer(); RatingBadge(value: p.overall)
                                Button("On") { if let o = outId { if match.substitute(out: o, benchIndex: i) { outId = nil } } }.controlSize(.small).disabled(outId == nil || t.subsUsed >= 5) }
                        }
                    }
                }
            }.padding(12)
        }
    }

    func qslider(_ title: String, _ v: Int, _ set: @escaping (Int) -> Void) -> some View {
        HStack { Text(title).font(.caption).frame(width: 64, alignment: .leading); Slider(value: Binding(get: { Double(v) }, set: { set(Int($0.rounded())) }), in: 1...5, step: 1); Text("\(v)").font(.caption.monospacedDigit()).frame(width: 14) }
    }

    // MARK: full time
    var fulltime: some View {
        let w = store.w
        let r = match.engine.buildReport(date: w.date)
        return VStack(spacing: 0) {
            ScrollView { VStack(alignment: .leading, spacing: 12) { ReportBody(report: r, userClubId: w.userClubId)
                Panel(title: "Press conference", icon: "mic") { VStack(alignment: .leading, spacing: 8) { if let pr = match.pressResult { Text(pr).foregroundStyle(Theme.accent) } else { Text("The media want your reaction to the result.").font(.callout); HStack { ForEach(PressChoice.allCases) { c in Button(c.rawValue) { match.press = c; match.pressResult = c.reply } } } } } } }.padding(16) }
            Divider()
            HStack { Spacer(); Button("Continue") { store.finishLiveMatch() }.buttonStyle(.borderedProminent).tint(Theme.accent).keyboardShortcut(.defaultAction) }.padding(12)
        }
    }
}

struct ReportBody: View {
    @EnvironmentObject var store: GameStore
    let report: MatchReport; let userClubId: Int
    var body: some View {
        let w = store.w
        VStack(alignment: .leading, spacing: 12) {
            if let m = report.lines.first(where: { $0.id == report.motm }) {
                HStack { Image(systemName: "star.fill").foregroundStyle(Theme.gold); Text("Man of the match: \(m.name) (\(w.clubShort(m.home ? report.homeId : report.awayId))) – \(Fmt.dec(m.rating))").font(.headline) }.card()
            }
            Panel(title: "Post-match analysis", icon: "text.magnifyingglass") { VStack(alignment: .leading, spacing: 3) { ForEach(report.analysis, id: \.self) { Text("• " + $0) } } }
            HStack(alignment: .top, spacing: 12) {
                Panel(title: "Key events") {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(report.events.filter { [.goal, .penaltyGoal, .red, .yellow, .sub, .penaltyMiss, .injury].contains($0.type) }) { ev in
                            HStack(alignment: .top) { Text(ev.label).font(.caption.monospacedDigit().bold()).frame(width: 46, alignment: .trailing); Image(systemName: ev.type.icon).foregroundStyle(ev.type == .yellow ? .yellow : (ev.type == .red ? Theme.bad : .secondary)).frame(width: 16); Text(ev.text).font(.callout) }
                        }
                    }
                }.frame(maxWidth: .infinity)
                Panel(title: "Statistics") {
                    VStack(spacing: 4) {
                        row("Possession", "\(Int(report.homeStats.possession))%", "\(Int(report.awayStats.possession))%")
                        row("Shots (on target)", "\(report.homeStats.shots) (\(report.homeStats.onTarget))", "\(report.awayStats.shots) (\(report.awayStats.onTarget))")
                        row("Expected goals", Fmt.dec(report.homeStats.xg, 2), Fmt.dec(report.awayStats.xg, 2))
                        row("Pass accuracy", "\(Int(report.homeStats.passAccuracy * 100))%", "\(Int(report.awayStats.passAccuracy * 100))%")
                        row("Corners", "\(report.homeStats.corners)", "\(report.awayStats.corners)")
                        row("Fouls", "\(report.homeStats.fouls)", "\(report.awayStats.fouls)")
                        row("Offsides", "\(report.homeStats.offsides)", "\(report.awayStats.offsides)")
                        row("Cards (Y/R)", "\(report.homeStats.yellow)/\(report.homeStats.red)", "\(report.awayStats.yellow)/\(report.awayStats.red)")
                    }
                }.frame(maxWidth: .infinity)
            }
            HStack(alignment: .top, spacing: 12) { ratings(true, w); ratings(false, w) }
        }
    }
    func row(_ t: String, _ a: String, _ b: String) -> some View { HStack { Text(a).frame(width: 70, alignment: .leading).bold(); Spacer(); Text(t).font(.caption).foregroundStyle(.secondary); Spacer(); Text(b).frame(width: 70, alignment: .trailing).bold() }.font(.callout.monospacedDigit()) }
    func ratings(_ home: Bool, _ w: World) -> some View {
        Panel(title: "Player ratings – \(w.clubName(home ? report.homeId : report.awayId))") {
            VStack(spacing: 2) {
                ForEach(report.lines.filter { $0.home == home }.sorted { ($0.started ? 0 : 1, -$0.rating) < ($1.started ? 0 : 1, -$1.rating) }) { l in
                    HStack { PosTag(pos: l.pos); Text(l.name); if l.goals > 0 { Text(String(repeating: "⚽︎", count: l.goals)).font(.caption) }; if l.assists > 0 { Text("A\(l.assists)").font(.caption).foregroundStyle(.secondary) }; if l.yellow > 0 { Image(systemName: "square.fill").foregroundStyle(.yellow).font(.caption) }; if l.red > 0 { Image(systemName: "square.fill").foregroundStyle(Theme.bad).font(.caption) }; if l.injured { Image(systemName: "cross.case.fill").foregroundStyle(Theme.bad).font(.caption) }; Spacer(); if !l.started { Text("sub").font(.caption2).foregroundStyle(.secondary) }; PerfBadge(value: l.rating) }
                }
            }
        }.frame(maxWidth: .infinity)
    }
}

struct MatchReportView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) var dismiss
    let fixtureId: Int
    var body: some View {
        let w = store.w
        VStack(spacing: 0) {
            if let r = w.report(for: fixtureId) {
                HStack { Text("\(w.clubName(r.homeId)) \(r.hg) - \(r.ag) \(w.clubName(r.awayId))").font(.title2.bold()); Spacer(); Text("\(Fmt.date(r.date)) • attendance \(Fmt.grouped(r.attendance))").foregroundStyle(.secondary); Button("Close") { dismiss() }.keyboardShortcut(.cancelAction) }.padding()
                Divider()
                ScrollView { ReportBody(report: r, userClubId: w.userClubId).padding(16) }
            } else { EmptyNote(text: "No detailed report stored for this match."); Button("Close") { dismiss() } }
        }
    }
}

enum TeamTalk: String, CaseIterable, Identifiable { case calm = "Stay calm", motivate = "Motivate", demand = "Demand more", relax = "Relax them", aggressive = "Aggressive"; var id: String { rawValue } }
enum PressChoice: String, CaseIterable, Identifiable {
    case praise = "Praise the team", criticise = "Criticise the team", opposition = "Credit the opposition", blame = "Take the blame"
    var id: String { rawValue }
    var reply: String { switch self { case .praise: return "You praised the players."; case .criticise: return "You publicly criticised the performance."; case .opposition: return "You credited the opposition."; case .blame: return "You took the responsibility yourself." } }
}
