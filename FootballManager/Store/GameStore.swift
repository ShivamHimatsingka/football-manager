import SwiftUI
import AppKit

enum SidebarItem: String, CaseIterable, Identifiable {
    case home = "Home", inbox = "Inbox", squad = "Squad", tactics = "Tactics", transfers = "Transfers", training = "Training", staff = "Staff"
    case competitions = "Competitions", fixtures = "Fixtures", finances = "Finances", sponsorships = "Sponsorships", club = "Club"
    case scouting = "Scouting", statistics = "Statistics", history = "History", settings = "Settings"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: return "house.fill"; case .inbox: return "tray.fill"; case .squad: return "person.3.fill"; case .tactics: return "rectangle.split.3x3.fill"
        case .transfers: return "arrow.left.arrow.right"; case .training: return "figure.run"; case .staff: return "person.2.badge.gearshape.fill"
        case .competitions: return "trophy.fill"; case .fixtures: return "calendar"; case .finances: return "chart.line.uptrend.xyaxis"
        case .sponsorships: return "signature"; case .club: return "building.columns.fill"; case .scouting: return "binoculars.fill"
        case .statistics: return "chart.bar.xaxis"; case .history: return "clock.arrow.circlepath"; case .settings: return "gearshape.fill"
        }
    }
}

struct AppSettings: Codable {
    var appearance: Int = 0          // 0 system, 1 light, 2 dark
    var sound = true
    var commentarySpeed = 1.0        // multiplier for pause after key events
    var simSpeed = 0.35              // seconds per match minute
    var autosaveDays = 7             // 0 = off
    var currency: Currency = .eur
    var dateFormat: DateFormatStyle = .long
}

@MainActor
final class GameStore: ObservableObject {
    @Published var world: World? { didSet { if !applyingBatch { worldVersion &+= 1 } } }
    @Published var selection: SidebarItem = .home
    @Published var isAdvancing = false
    @Published var liveMatch: LiveMatch?
    @Published var notice: String?
    @Published var openPlayerId: Int?
    @Published var settings: AppSettings { didSet { persistSettings(); applySettings() } }
    @Published var lastSaved: Date?
    @Published var saveError: String?
    private var advanceTask: Task<Void, Never>?

    init() {
        if let d = UserDefaults.standard.data(forKey: "fm.settings"), let s = try? JSONDecoder().decode(AppSettings.self, from: d) { settings = s } else { settings = AppSettings() }
        applySettings()
        // Quitting (⌘Q, logout, restart) writes an autosave so no progress is lost.
        quitObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveOnQuit() }
        }
    }
    private var quitObserver: NSObjectProtocol?
    func saveOnQuit() {
        guard let w = world else { return }
        advanceTask?.cancel()
        try? SaveManager.save(w, auto: true)
    }
    func persistSettings() { if let d = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(d, forKey: "fm.settings") } }
    func applySettings() {
        Fmt.currency = settings.currency; Fmt.dateStyle = settings.dateFormat
        NSApp?.appearance = settings.appearance == 0 ? nil : NSAppearance(named: settings.appearance == 1 ? .aqua : .darkAqua)
    }

    var w: World { world! }
    var hasWorld: Bool { world != nil }
    func mutate(_ f: (inout World) -> Void) { guard world != nil else { return }; f(&world!) }
    func say(_ s: String) { notice = s }
    func beep(_ name: String) { if settings.sound { NSSound(named: NSSound.Name(name))?.play() } }

    // MARK: career
    func start(world newWorld: World, clubId: Int) {
        var nw = newWorld
        WorldGenerator.startCareer(&nw, clubId: clubId)
        world = nw
        selection = .home
        save(auto: false, quiet: true)
    }
    func load(_ meta: SaveMeta) {
        do { var lw = try SaveManager.load(id: meta.id); RealWorld.repairGrounds(&lw); CupEngine.addToOlderSave(&lw); world = lw; selection = .home; lastSaved = meta.savedAt } catch { saveError = error.localizedDescription }
    }
    func save(auto: Bool, quiet: Bool = false) {
        guard let w = world else { return }
        do { try SaveManager.save(w, auto: auto); lastSaved = Date(); if !auto && !quiet { notice = "Game saved." } }
        catch { saveError = "Could not save: \(error.localizedDescription)" }
    }
    func quitToMenu() { pause(); save(auto: false, quiet: true); world = nil; liveMatch = nil }

    // MARK: time
    func pause() { advanceTask?.cancel(); advanceTask = nil; isAdvancing = false }

    private func maybeAutosave() {
        guard let w = world, settings.autosaveDays > 0, w.daysSinceAutosave >= settings.autosaveDays else { return }
        world!.daysSinceAutosave = 0
        let snapshot = world!
        // Encoding a whole world takes a moment, so autosave writes in the background.
        Task.detached(priority: .utility) {
            do { try SaveManager.save(snapshot, auto: true); await MainActor.run { self.lastSaved = Date() } }
            catch { await MainActor.run { self.saveError = "Could not autosave: \(error.localizedDescription)" } }
        }
    }

    /// Bumped whenever the world changes outside the day loop, so a background batch never overwrites the manager's own changes.
    private var worldVersion = 0
    private var applyingBatch = false

    /// Run days until `stop` returns true. Stops for the user's match, dismissal or urgent mail.
    /// Days are simulated off the main thread so the window stays responsive.
    private func run(maxDays: Int, until: @escaping (World) -> Bool) {
        guard world != nil, !isAdvancing, liveMatch == nil else { return }
        isAdvancing = true
        advanceTask = Task { [weak self] in
            guard let self else { return }
            var days = 0
            while !Task.isCancelled && days < maxDays, let start = self.world {
                let version = self.worldVersion
                let left = maxDays - days
                let (local, stopResult, n, reached) = await Task.detached(priority: .userInitiated) { () -> (World, DayStop, Int, Bool) in
                    var l = start; var stop = DayStop.none; var n = 0; var reached = false
                    let t0 = Date()
                    // Publish at least every ~quarter second so the date and inbox visibly move.
                    while n < left && Date().timeIntervalSince(t0) < 0.25 {
                        stop = GameEngine.tick(&l); n += 1
                        if stop != .none { break }
                        if until(l) { reached = true; break }
                    }
                    return (l, stop, n, reached)
                }.value
                if Task.isCancelled { break }
                // The manager changed something while the batch ran: redo those days from their version of the world.
                if version != self.worldVersion { continue }
                self.applyingBatch = true; self.world = local; self.applyingBatch = false
                days += n
                if case .userMatch(let id) = stopResult { self.prepareMatch(id); break }
                if stopResult == .dismissed || stopResult == .attention || reached { break }
            }
            if !Task.isCancelled { self.maybeAutosave(); self.isAdvancing = false }
        }
    }

    func advanceOneDay() { run(maxDays: 1) { _ in true } }
    func continueToNextMatch() {
        if let f = w.todaysUserFixture() { prepareMatch(f.id); return }
        run(maxDays: 400) { $0.todaysUserFixture() != nil }
    }
    func advance(to date: GameDate) { run(maxDays: 800) { $0.date >= date } }

    // MARK: match
    func prepareMatch(_ fixtureId: Int) {
        guard world != nil, let f = w.fixtures.first(where: { $0.id == fixtureId }), !f.played else { return }
        var local = world!
        let eng = MatchService.makeEngine(&local, fixture: f, commentary: true)
        world = local
        liveMatch = LiveMatch(engine: eng, fixture: f, userIsHome: f.home == w.userClubId, store: self)
    }

    func finishLiveMatch() {
        guard let lm = liveMatch else { return }
        if !lm.engine.finished { lm.engine.playToEnd() }
        mutate { MatchService.apply(&$0, fixtureId: lm.fixture.id, engine: lm.engine) }
        let press = lm.press
        let f = lm.fixture
        if let c = press {
            mutate { w in
                let uid = w.userClubId
                let r = f.result(for: uid) == "-" ? (f.home == uid ? (lm.engine.hg > lm.engine.ag ? "W" : (lm.engine.hg == lm.engine.ag ? "D" : "L")) : (lm.engine.ag > lm.engine.hg ? "W" : (lm.engine.hg == lm.engine.ag ? "D" : "L"))) : f.result(for: uid)
                let margin = f.home == uid ? lm.engine.hg - lm.engine.ag : lm.engine.ag - lm.engine.hg
                Decisions.press(&w, choice: c, margin: margin, won: r == "W", lost: r == "L")
            }
        }
        liveMatch = nil
        mutate { _ = GameEngine.finishDay(&$0) }
        if w.phase == .dismissed { selection = .home }
        maybeAutosave()
    }
    /// Apply a tactics change and charge the familiarity cost it deserves.
    func tac(_ f: (inout World) -> Void) {
        guard world != nil else { return }
        let uid = w.userClubId
        let old = w.club(uid).tactics
        f(&world!)
        let new = w.club(uid).tactics
        if old != new { mutate { Decisions.tacticsChanged(&$0, old: old, new: new) } }
    }
    func quickSim(_ fixtureId: Int) {
        prepareMatch(fixtureId)
        liveMatch?.engine.playToEnd()
        finishLiveMatch()
    }
}
