import XCTest
import SwiftUI
import AppKit
@testable import FootballManager

@MainActor
final class ScreenshotTests: XCTestCase {
    func snap(_ host: NSView, _ name: String) {
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        if let d = rep.representation(using: .png, properties: [:]) {
            try? d.write(to: URL(fileURLWithPath: "/tmp/fm_shots/\(name).png"))
        }
    }
    func testScreenshots() throws {
        try FileManager.default.createDirectory(atPath: "/tmp/fm_shots", withIntermediateDirectories: true)
        SaveManager.directory = FileManager.default.temporaryDirectory.appendingPathComponent("fm-shots-\(UUID().uuidString)")
        let store = GameStore()
        let w = WorldGenerator.newWorld(careerName: "Shots", managerName: "Alex Morgan", startSeason: 2026, clubsPerDivision: 16, difficulty: .normal, seed: 21)
        store.start(world: w, clubId: 5)
        // play ~ 10 weeks
        var n = 0
        while n < 90 { n += 1; store.mutate { if let f = $0.todaysUserFixture() { MatchService.simulate(&$0, fixtureId: f.id) }; _ = GameEngine.finishDay(&$0) } }
        let host = NSHostingView(rootView: RootView().environmentObject(store).frame(width: 1600, height: 1000))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1600, height: 1000), styleMask: [.titled], backing: .buffered, defer: false)
        win.contentView = host
        win.orderFrontRegardless()
        for item in SidebarItem.allCases { store.selection = item; snap(host, item.rawValue) }
        store.selection = .squad
        store.openPlayerId = store.w.squad(of: store.w.userClubId).first!.id
        snap(host, "PlayerProfile")
        store.openPlayerId = nil
        // live match
        store.mutate { $0.date = $0.nextUserFixture()!.date }
        store.prepareMatch(store.w.todaysUserFixture()!.id)
        snap(host, "MatchPreview")
        let lm = store.liveMatch!
        lm.fast = false; lm.kickOff(); lm.engine.homePoss += 0
        for _ in 0..<60 { lm.engine.autoManage(isHome: true); lm.engine.autoManage(isHome: false); lm.engine.step() }
        lm.paused = true; lm.tick += 1
        snap(host, "MatchLive")
    }
}
