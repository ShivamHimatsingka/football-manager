import XCTest
import SwiftUI
import AppKit
@testable import FootballManager

@MainActor
final class FootballManagerTests: XCTestCase {
    override func setUp() {
        SaveManager.directory = FileManager.default.temporaryDirectory.appendingPathComponent("fm-tests-\(UUID().uuidString)")
    }

    func makeStore(perDiv: Int = 10) -> GameStore {
        let store = GameStore()
        let w = WorldGenerator.newWorld(careerName: "UI Test", managerName: "Tester", startSeason: 2026, clubsPerDivision: perDiv, difficulty: .normal, seed: 7)
        store.start(world: w, clubId: 3)
        return store
    }

    func testEngineSelfTest() { XCTAssertTrue(SelfTest.run(seasons: 1, verbose: false)) }

    func testFixturesRoundRobin() {
        var rng = SeededRNG(seed: 1)
        let rounds = FixtureGenerator.doubleRoundRobin(Array(0..<10), rng: &rng)
        XCTAssertEqual(rounds.count, 18)
        var pairs = Set<String>()
        for r in rounds { for (h, a) in r { pairs.insert("\(h)-\(a)") } }
        XCTAssertEqual(pairs.count, 90)
    }

    func testMatchProducesValidResult() {
        var w = WorldGenerator.newWorld(careerName: "t", managerName: "t", startSeason: 2026, clubsPerDivision: 8, difficulty: .normal, seed: 3)
        WorldGenerator.startCareer(&w, clubId: 0)
        let f = w.fixtures.first { $0.division == 1 }!
        MatchService.simulate(&w, fixtureId: f.id)
        let r = w.fixtures.first { $0.id == f.id }!
        XCTAssertTrue(r.played); XCTAssertTrue(r.hg >= 0 && r.ag >= 0 && r.hg < 15)
    }

    func testStrongerTeamsWinMore() {
        var w = WorldGenerator.newWorld(careerName: "t", managerName: "t", startSeason: 2026, clubsPerDivision: 8, difficulty: .normal, seed: 5)
        WorldGenerator.startCareer(&w, clubId: 0)
        var strongPts = 0, weakPts = 0
        for _ in 0..<60 {
            let f = Fixture(id: 9000 + w.nextFixtureId, season: 2026, division: 0, round: 1, date: w.date, home: 0, away: 15)
            w.fixtures.append(f); w.nextFixtureId += 1
            MatchService.simulate(&w, fixtureId: f.id)
            let r = w.fixtures.first { $0.id == f.id }!
            if r.hg > r.ag { strongPts += 3 } else if r.hg == r.ag { strongPts += 1; weakPts += 1 } else { weakPts += 3 }
        }
        XCTAssertGreaterThan(strongPts, weakPts)
    }

    func testSaveLoadExactState() throws {
        let store = makeStore()
        for _ in 0..<20 { store.mutate { _ = GameEngine.finishDay(&$0) } }
        let before = store.w
        try SaveManager.save(before, auto: false)
        let meta = SaveManager.list().first!
        let after = try SaveManager.load(id: meta.id)
        XCTAssertEqual(after.date, before.date)
        XCTAssertEqual(after.players.count, before.players.count)
        XCTAssertEqual(after.fixtures.filter { $0.played }.count, before.fixtures.filter { $0.played }.count)
        XCTAssertEqual(after.userClub.balance, before.userClub.balance)
        XCTAssertEqual(after.messages.count, before.messages.count)
    }

    func testTransferAndFinance() {
        let store = makeStore()
        store.mutate { $0.date = GameDate(2026, 7, 5) }
        let w = store.w
        let target = w.players.dict.values.filter { $0.clubId >= 0 && $0.clubId != w.userClubId && $0.value < 400_000 && $0.level == .first }.first!
        store.mutate { $0.clubs[$0.userClubId]!.transferBudget = 5_000_000 }
        let err = store.mutateReturning { TransferEngine.submitBid(&$0, buyer: $0.userClubId, playerId: target.id, kind: .transfer, fee: 3_000_000) }
        XCTAssertNil(err)
        for _ in 0..<5 { store.mutate { _ = GameEngine.finishDay(&$0) } }
        let offer = store.w.transferOffers.first { $0.playerId == target.id && $0.buyer == store.w.userClubId }!
        XCTAssertEqual(offer.status, .accepted)
        let balBefore = store.w.userClub.balance
        let e2 = store.mutateReturning { TransferEngine.completeUserDeal(&$0, offerId: offer.id, wage: 5000, years: 3, signing: 0) }
        XCTAssertNil(e2)
        XCTAssertEqual(store.w.players[target.id]!.clubId, store.w.userClubId)
        XCTAssertEqual(store.w.userClub.balance, balBefore - 3_000_000)
        XCTAssertTrue(store.w.books[store.w.userClubId]!.transactions.contains { $0.cat == .transferFees })
    }

    func testSponsorNegotiation() {
        let store = makeStore()
        store.mutate { SponsorEngine.monthly(&$0) }
        store.mutate { $0.sponsorOffers = [] ; let o = SponsorEngine.makeOffer(&$0, clubId: $0.userClubId, slot: .secondary); $0.sponsorOffers.append(o) }
        let o = store.w.sponsorOffers[0]
        let r = store.mutateReturning { SponsorEngine.negotiate(&$0, offerId: o.id, annual: o.annual, years: o.years) }
        if case .accepted = r {} else { XCTFail("fair ask should be accepted") }
        XCTAssertTrue(store.w.deals.contains { $0.sponsor == o.sponsor && $0.clubId == store.w.userClubId })
    }

    func testAllScreensRender() {
        let store = makeStore()
        for _ in 0..<30 { store.mutate { _ = GameEngine.finishDay(&$0) } }
        let host = NSHostingView(rootView: RootView().environmentObject(store).frame(width: 1400, height: 900))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1400, height: 900), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        win.contentView = host
        for item in SidebarItem.allCases {
            store.selection = item
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            host.layoutSubtreeIfNeeded()
        }
        store.openPlayerId = store.w.squad(of: store.w.userClubId).first!.id
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        store.openPlayerId = nil
    }

    func testLiveMatchFlow() {
        let store = makeStore()
        store.mutate { $0.date = $0.nextUserFixture()!.date }
        let f = store.w.todaysUserFixture()!
        store.prepareMatch(f.id)
        XCTAssertNotNil(store.liveMatch)
        let host = NSHostingView(rootView: RootView().environmentObject(store).frame(width: 1400, height: 900))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1400, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        win.contentView = host
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let lm = store.liveMatch!
        lm.fast = true
        lm.kickOff()
        let exp = expectation(description: "match ends")
        Task { while lm.phase != .fulltime { if lm.phase == .halftime { lm.resume() }; try? await Task.sleep(nanoseconds: 20_000_000) }; exp.fulfill() }
        wait(for: [exp], timeout: 60)
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        store.finishLiveMatch()
        XCTAssertNil(store.liveMatch)
        XCTAssertTrue(store.w.fixtures.first { $0.id == f.id }!.played)
        XCTAssertNotNil(store.w.report(for: f.id))
    }

    func testPromotionRelegationConfigurable() {
        var w = WorldGenerator.newWorld(careerName: "t", managerName: "t", startSeason: 2026, clubsPerDivision: 8, difficulty: .easy, seed: 11)
        WorldGenerator.startCareer(&w, clubId: 9)
        XCTAssertEqual(w.clubIds(inDivision: 1).count, 8)
        var guardN = 0
        while w.season == 2026 && guardN < 500 { guardN += 1; if let f = w.todaysUserFixture() { MatchService.simulate(&w, fixtureId: f.id) }; _ = GameEngine.finishDay(&w); if w.phase == .dismissed { BoardEngine.acceptJob(&w, clubId: w.dismissalOffers[0]) } }
        XCTAssertEqual(w.season, 2027)
        let h = w.history[0]
        XCTAssertEqual(h.promoted.count, BoardEngine.promotionSlots(8))
        XCTAssertTrue(h.promoted.allSatisfy { w.club($0).division == 1 })
        XCTAssertEqual(w.clubIds(inDivision: 2).count, 8)
    }
}

@MainActor
final class RealPlayerTests: XCTestCase {
    func testRealPlayersInjected() {
        let w = WorldGenerator.newWorld(careerName: "t", managerName: "t", startSeason: 2026, clubsPerDivision: 16, difficulty: .normal, seed: 9)
        let real = w.players.dict.values.filter { $0.isReal }
        print("REAL PLAYERS IN WORLD:", real.count, "of", w.players.count)
        XCTAssertGreaterThan(real.count, 200)
        XCTAssertTrue(real.contains { $0.name == "Erling Haaland" })
        let names = w.players.dict.values.map { $0.name }
        XCTAssertEqual(names.count, Set(names).count, "names unique")
    }
}

@MainActor
final class RealWorldTests: XCTestCase {
    func testRealWorldFullSeason() {
        guard var w = RealWorld.newWorld(careerName: "r", managerName: "t", difficulty: .normal, seed: 4) else { return XCTFail("real_world.json missing") }
        let n1 = w.size(of: 1), n2 = w.size(of: 2)
        XCTAssertEqual(n1, 20); XCTAssertGreaterThanOrEqual(n2, 20)
        XCTAssertGreaterThan(w.size(of: 3), 100, "clubs abroad are present as a transfer market")
        XCTAssertEqual(w.date, GameDate(2026, 6, 1), "career starts in June")
        XCTAssertTrue(w.clubs.all.contains { $0.name == "Arsenal" })
        XCTAssertTrue(w.clubs.all.allSatisfy { c in w.squad(of: c.id).filter { $0.position == .GK }.count >= 2 })
        let real = w.players.dict.values.filter { $0.isReal }.count
        print("REAL WORLD:", w.clubs.count, "clubs,", real, "real players,", w.players.count - real, "generated fillers")
        WorldGenerator.startCareer(&w, clubId: 3)
        XCTAssertNotNil(w.cup, "a domestic cup is scheduled")
        XCTAssertEqual(w.continental?.entrants?.count, 32, "the Champions Cup has 32 clubs")
        XCTAssertEqual(w.continental?.entrants?.filter { w.club($0).division == 1 }.count, 4, "four clubs from the home league")
        XCTAssertEqual(w.fixtures.filter { $0.isContinental }.count, 16, "16 first-round ties drawn")
        XCTAssertGreaterThan(w.clubs.all.filter { $0.rivals.count > 0 }.count, 20, "real derbies are loaded")
        var n = 0, cupWinner: Int?, ccWinner: Int?
        while w.season == 2026 && n < 500 { n += 1; if let f = w.todaysUserFixture() { MatchService.simulate(&w, fixtureId: f.id) }; _ = GameEngine.finishDay(&w); if let c = w.cup?.winner { cupWinner = c }; if let c = w.continental?.winner { ccWinner = c }; if w.phase == .dismissed { BoardEngine.acceptJob(&w, clubId: w.dismissalOffers[0]) } }
        XCTAssertNotNil(cupWinner, "the cup produced a winner")
        XCTAssertNotNil(ccWinner, "the Champions Cup produced a winner")
        print("CHAMPIONS CUP winner:", ccWinner.map { w.clubName($0) } ?? "-")
        XCTAssertEqual(w.continental?.entrants?.count, 32, "next season's Champions Cup is drawn")
        XCTAssertTrue(w.continental!.entrants!.filter { w.club($0).division == 1 }.allSatisfy { (w.lastTopFour ?? []).contains($0) }, "home entrants are last season's top four")
        XCTAssertEqual(w.season, 2027)
        XCTAssertEqual(w.size(of: 1), n1); XCTAssertEqual(w.size(of: 2), n2)
        XCTAssertEqual(w.history[0].table2.count, n2)
        XCTAssertTrue(w.history[0].table1.allSatisfy { $0.played == (n1 - 1) * 2 })
        XCTAssertTrue(w.history[0].table2.allSatisfy { $0.played == (n2 - 1) * 2 })
    }
}

@MainActor
final class RealCountriesTests: XCTestCase {
    func testEveryPlayableCountryStartsAndRuns() {
        for country in RealWorld.countries {
            guard var w = RealWorld.newWorld(careerName: "c", managerName: "t", difficulty: .normal, seed: 3, country: country) else { return XCTFail("no data") }
            let n1 = w.size(of: 1), n2 = w.size(of: 2)
            XCTAssertGreaterThanOrEqual(n1, 10, country); XCTAssertGreaterThanOrEqual(n2, 10, country)
            XCTAssertEqual(n1 % 2, 0, country); XCTAssertEqual(n2 % 2, 0, country)
            let top = w.clubs.all.filter { $0.division == 1 }.sorted { $0.reputation > $1.reputation }[n1 / 2]
            WorldGenerator.startCareer(&w, clubId: top.id)
            var n = 0
            while n < 60 { n += 1; if let f = w.todaysUserFixture() { MatchService.simulate(&w, fixtureId: f.id) }; _ = GameEngine.finishDay(&w) }
            XCTAssertTrue(w.clubs.all.filter { $0.division <= 2 }.allSatisfy { w.squad(of: $0.id).filter { $0.position == .GK }.count >= 2 }, country)
            print("COUNTRY OK", country, n1, n2, w.size(of: 3))
        }
    }
}

@MainActor
final class RealWorldLongTests: XCTestCase {
    func testThreeSeasonsFromJune() throws {
        var w = RealWorld.newWorld(careerName: "r", managerName: "t", difficulty: .normal, seed: 8)!
        let n1 = w.size(of: 1), n2 = w.size(of: 2)
        XCTAssertEqual(w.date, GameDate(2026, 6, 1))
        XCTAssertTrue(w.fixtures.filter { !$0.isFriendly }.allSatisfy { $0.date > w.date }, "no fixtures scheduled in the past")
        WorldGenerator.startCareer(&w, clubId: 22)
        var seasons = 0, n = 0
        while seasons < 3 && n < 1700 {
            n += 1
            let s = w.season
            if let f = w.todaysUserFixture() {
                let eng = MatchService.makeEngine(&w, fixture: f, commentary: true)
                eng.playToEnd(); MatchService.apply(&w, fixtureId: f.id, engine: eng)
            }
            _ = GameEngine.finishDay(&w)
            if w.phase == .dismissed { BoardEngine.acceptJob(&w, clubId: w.dismissalOffers[0]) }
            if w.season != s { seasons += 1; XCTAssertEqual(w.size(of: 1), n1); XCTAssertEqual(w.size(of: 2), n2)
                XCTAssertTrue(w.fixtures.filter { !$0.isFriendly }.count > 0) }
        }
        XCTAssertEqual(seasons, 3)
        XCTAssertTrue(w.players.dict.values.allSatisfy { $0.clubId == -1 || w.clubs[$0.clubId] != nil })
        XCTAssertTrue(w.clubs.all.allSatisfy { $0.balance > -400_000_000 })
        for c in w.clubs.all { XCTAssertGreaterThanOrEqual(w.squad(of: c.id).filter { $0.position == .GK }.count, 1, "\(c.name) has a goalkeeper") }
        let d = try SaveManager.encode(w); let w2 = try SaveManager.decode(d)
        XCTAssertEqual(w2.season, w.season); XCTAssertEqual(w2.realMode, true)
        print("REAL 3 SEASONS OK, history:", w.history.map { "\($0.season): \(w.clubName($0.champion1))" })
    }
}

@MainActor
final class DecisionImpactTests: XCTestCase {
    func world() -> World {
        var w = RealWorld.newWorld(careerName: "d", managerName: "t", difficulty: .normal, seed: 12)!
        WorldGenerator.startCareer(&w, clubId: 5); return w
    }
    func testDemotionScalesWithStanding() {
        var w = world(); let squad = w.squad(of: w.userClubId).filter { $0.level == .first }
        let star = squad.first!, fringe = squad.last!
        for id in [star.id, fringe.id] { w.players[id]!.role = .keyPlayer; w.players[id]!.morale = 80; w.players[id]!.personality = .determined }
        Decisions.setRole(&w, star.id, .backup); Decisions.setRole(&w, fringe.id, .backup)
        let dStar = 80 - w.players[star.id]!.morale, dFringe = 80 - w.players[fringe.id]!.morale
        XCTAssertGreaterThan(dStar, dFringe, "demoting the best player hurts more")
        XCTAssertGreaterThan(dFringe, 0)
    }
    func testTacticsChangeCostScales() {
        var w = world(); let uid = w.userClubId
        let base = w.club(uid).tactics
        var small = base; small.pressing = min(5, base.pressing + 1)
        var big = base; big.setFormation(base.formation == .f352 ? .f442 : .f352); big.mentality = .ultraAttacking; big.highPress = true
        w.clubs[uid]!.chemistry = 80; Decisions.tacticsChanged(&w, old: base, new: small); let c1 = 80 - w.club(uid).chemistry
        w.clubs[uid]!.chemistry = 80; Decisions.tacticsChanged(&w, old: base, new: big); let c2 = 80 - w.club(uid).chemistry
        XCTAssertGreaterThan(c2, c1 * 3); XCTAssertGreaterThan(c1, 0)
    }
    func testJobOfferCanBeAccepted() {
        var w = world(); let old = w.userClubId
        Inbox.send(&w, .board, "Owner", "Job offer", "x", action: .jobOffer(0))
        BoardEngine.acceptJob(&w, clubId: 0)
        XCTAssertEqual(w.userClubId, 0); XCTAssertNotEqual(w.userClubId, old); XCTAssertEqual(w.phase, .active)
        XCTAssertFalse(w.club(0).board.objectives.isEmpty)
    }
    func testTicketPriceAffectsAttendance() {
        var w = world(); let uid = w.userClubId
        let f = Fixture(id: 99991, season: 2026, division: 1, round: 1, date: w.date, home: uid, away: 0)
        let normal = MatchService.attendance(w, fixture: f)
        w.clubs[uid]!.ticketPrice *= 2
        let pricey = MatchService.attendance(w, fixture: f)
        XCTAssertLessThan(pricey, normal)
    }
    func testSellingStarHurtsMoraleMoreThanFringe() {
        var a = world(), b = world(); let uid = a.userClubId
        let sq = a.squad(of: uid).filter { $0.level == .first }
        for w in [0, 1] { _ = w }
        for id in a.players.dict.keys where a.players[id]!.clubId == uid { a.players[id]!.morale = 70; b.players[id]!.morale = 70 }
        Decisions.departure(&a, player: sq.first!, club: uid, sold: true)
        Decisions.departure(&b, player: sq.last!, club: uid, sold: true)
        let other = sq[sq.count / 2].id
        XCTAssertLessThan(a.players[other]!.morale, b.players[other]!.morale)
    }
}


@MainActor
final class FormationTests: XCTestCase {
    func world() -> World { var w = RealWorld.newWorld(careerName: "f", managerName: "t", difficulty: .normal, seed: 31)!; WorldGenerator.startCareer(&w, clubId: 4); return w }

    func testChangingFormationKeepsYourPlayers() {
        var w = world(); let uid = w.userClubId
        let before = Set(w.club(uid).lineup)
        w.clubs[uid]!.tactics.setFormation(.f352)
        AIManager.refitLineup(&w, clubId: uid)
        XCTAssertEqual(Set(w.club(uid).lineup), before, "same eleven, re-seated")
        XCTAssertEqual(w.club(uid).lineup.count, 11)
        XCTAssertEqual(w.club(uid).lineup.filter { $0 >= 0 }.count, 11)
    }
    func testCustomShapeIsKeptAndSaved() throws {
        var w = world(); let uid = w.userClubId
        w.clubs[uid]!.tactics.slots[9].y = 0.95; w.clubs[uid]!.tactics.slots[9].x = 0.2
        w.clubs[uid]!.tactics.formation = .custom; w.clubs[uid]!.tactics.customName = "Mine"
        w.clubs[uid]!.savedFormations = [SavedFormation(id: 1, name: "Mine", slots: w.clubs[uid]!.tactics.slots)]
        let w2 = try SaveManager.decode(try SaveManager.encode(w))
        XCTAssertEqual(w2.club(uid).tactics.slots[9].x, 0.2, accuracy: 0.0001)
        XCTAssertEqual(w2.club(uid).tactics.formation, .custom)
        XCTAssertEqual(w2.club(uid).savedFormations?.first?.name, "Mine")
        XCTAssertTrue(w2.club(uid).tactics.shapeName.contains("custom"))
    }
    func testPlacingSlotsHigherShiftsAttackAndDefence() {
        var w = world(); let uid = w.userClubId
        let f = w.fixtures.first { $0.home == uid && !$0.isFriendly } ?? w.fixtures.first { !$0.isFriendly }!
        w.clubs[uid]!.tactics.setFormation(.f433)
        let eng = MatchService.makeEngine(&w, fixture: f, commentary: false)
        let userHome = f.home == uid
        eng.recalc(); let base = userHome ? eng.strengths.0 : eng.strengths.1
        if userHome { for i in eng.home.pitch.indices where eng.home.pitch[i].slotPos != .GK { eng.home.pitch[i].depthShift = 0.3 } }
        else { for i in eng.away.pitch.indices where eng.away.pitch[i].slotPos != .GK { eng.away.pitch[i].depthShift = 0.3 } }
        eng.invalidate(); let pushed = userHome ? eng.strengths.0 : eng.strengths.1
        XCTAssertGreaterThan(pushed.attack, base.attack); XCTAssertLessThan(pushed.defense, base.defense)
    }
    func testOldSavesStillLoad() throws {
        let w = world()
        let json = try (SaveManager.encode(w) as NSData).decompressed(using: .lzfse) as Data
        var root = try JSONSerialization.jsonObject(with: json) as! [String: Any]
        root["realMode"] = nil; root["usedNames"] = nil
        var players = root["players"] as! [[String: Any]]
        for i in players.indices { players[i]["look"] = nil; players[i]["isReal"] = nil }
        root["players"] = players
        let broken = try (JSONSerialization.data(withJSONObject: root) as NSData).compressed(using: .lzfse) as Data
        let loaded = try SaveManager.decode(broken)
        XCTAssertEqual(loaded.players.count, w.players.count)
        XCTAssertFalse(loaded.players.all.first!.isReal)
    }
    func testAssistantAdviceExists() {
        let w = world()
        XCTAssertNotNil(AssistantAdvice.suggest(w))
        XCTAssertFalse(KeyDates.upcoming(w).isEmpty)
    }
}


@MainActor
final class MatchRealismTests: XCTestCase {
    func testPlayStagingFollowsCommentary() {
        var w = WorldGenerator.newWorld(careerName: "t", managerName: "t", startSeason: 2026, clubsPerDivision: 8, difficulty: .normal, seed: 5)
        WorldGenerator.startCareer(&w, clubId: 0)
        let ids = w.clubIds(inDivision: 1)
        var staged = 0
        for k in 0..<30 {
            let f = Fixture(id: 80000 + k, season: 2026, division: 1, round: 1, date: w.date, home: ids[k % 8], away: ids[(k + 3) % 8])
            let e = MatchService.makeEngine(&w, fixture: f, commentary: true)
            while !e.finished {
                e.autoManage(isHome: true); e.autoManage(isHome: false); e.step()
                if let pl = e.play, pl.type == .goal {
                    let lay = PitchLayout.compute(e, time: 0, progress: 1)
                    // at the end of a goal move the ball is in the net of the scoring side
                    XCTAssertTrue(pl.home ? lay.ball.x > 0.97 : lay.ball.x < 0.03)
                    staged += 1
                }
            }
        }
        XCTAssertGreaterThan(staged, 10)
    }
    func testAverageGoalsRealistic() {
        var w = WorldGenerator.newWorld(careerName: "t", managerName: "t", startSeason: 2026, clubsPerDivision: 10, difficulty: .normal, seed: 9)
        WorldGenerator.startCareer(&w, clubId: 0)
        let ids = w.clubIds(inDivision: 1); var goals = 0, n = 0
        for k in 0..<120 {
            let h = ids[k % 10], a = ids[(k * 3 + 1) % 10]; if h == a { continue }
            let e = MatchService.makeEngine(&w, fixture: Fixture(id: 70000 + k, season: 2026, division: 1, round: 1, date: w.date, home: h, away: a), commentary: false)
            while !e.finished { e.autoManage(isHome: true); e.autoManage(isHome: false); e.step() }
            goals += e.hg + e.ag; n += 1
        }
        let avg = Double(goals) / Double(n)
        XCTAssertTrue((2.0...3.6).contains(avg), "average goals \(avg)")
    }
}
