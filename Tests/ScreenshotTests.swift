import XCTest
import SwiftUI
import AppKit
@testable import FootballManager

@MainActor
final class ScreenshotTests: XCTestCase {
    func snap(_ host: NSView, _ name: String) {
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        if let d = rep.representation(using: .png, properties: [:]) { try? d.write(to: URL(fileURLWithPath: "/tmp/fm_shots/\(name).png")) }
    }
    func testRealScreens() throws {
        try FileManager.default.createDirectory(atPath: "/tmp/fm_shots", withIntermediateDirectories: true)
        SaveManager.directory = FileManager.default.temporaryDirectory.appendingPathComponent("fm-shots-\(UUID().uuidString)")
        let store = GameStore()
        let w = RealWorld.newWorld(careerName: "Shots", managerName: "Alex Morgan", difficulty: .normal, seed: 21)!
        store.start(world: w, clubId: 0)
        for _ in 0..<40 { store.mutate { if let f = $0.todaysUserFixture() { MatchService.simulate(&$0, fixtureId: f.id) }; _ = GameEngine.finishDay(&$0) } }
        let host = NSHostingView(rootView: RootView().environmentObject(store).frame(width: 1600, height: 1000))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1600, height: 1000), styleMask: [.titled], backing: .buffered, defer: false)
        win.contentView = host; win.orderFrontRegardless()
        for item in SidebarItem.allCases { store.selection = item; snap(host, "S_\(item.rawValue)") }
        store.mutate { $0.date = $0.nextUserFixture()!.date }
        store.prepareMatch(store.w.todaysUserFixture()!.id)
        let lm = store.liveMatch!; store.liveMatch = nil; lm.phase = .live
        for _ in 0..<47 { lm.engine.autoManage(isHome: true); lm.engine.autoManage(isHome: false); lm.engine.step() }
        lm.tick += 1
        let h2 = NSHostingView(rootView: MatchFlowView(match: lm).environmentObject(store).frame(width: 1500, height: 900))
        let w2 = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1500, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        w2.contentView = h2; w2.orderFrontRegardless()
        snap(h2, "S_Match")
    }
}
