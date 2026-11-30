import XCTest
import SwiftUI
import AppKit
import SceneKit
@testable import FootballManager

@MainActor
final class ScreenshotTests: XCTestCase {
    func snap(_ host: NSView, _ name: String) {
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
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
        store.selection = .competitions; snap(host, "R_Competitions")
        store.selection = .squad; snap(host, "R_Squad")
        // live match view rendered directly (sheets are not captured)
        store.mutate { $0.date = $0.nextUserFixture()!.date }
        store.prepareMatch(store.w.todaysUserFixture()!.id)
        let lm = store.liveMatch!
        store.liveMatch = nil
        lm.phase = .live
        for _ in 0..<47 { lm.engine.autoManage(isHome: true); lm.engine.autoManage(isHome: false); lm.engine.step() }
        lm.tick += 1
        let h2 = NSHostingView(rootView: MatchFlowView(match: lm).environmentObject(store).frame(width: 1500, height: 900))
        let w2 = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1500, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        w2.contentView = h2; w2.orderFrontRegardless()
        snap(h2, "R_Match2D")
        func find(_ v: NSView) -> SCNView? { if let s = v as? SCNView { return s }; for c in v.subviews { if let f = find(c) { return f } }; return nil }
        for (name, mode) in [("broadcast", CamMode.broadcast), ("endzone", CamMode.endZone), ("tactical", CamMode.tactical)] {
            let h3 = NSHostingView(rootView: MatchPitch3D(match: lm, camMode: mode).frame(width: 1400, height: 800))
            let w3 = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1400, height: 800), styleMask: [.titled], backing: .buffered, defer: false)
            w3.contentView = h3; w3.orderFrontRegardless()
            h3.layoutSubtreeIfNeeded()
            if mode == .broadcast { for _ in 0..<10 { for _ in 0..<2 { lm.engine.autoManage(isHome: true); lm.engine.autoManage(isHome: false); lm.engine.step() }; lm.tick += 1; RunLoop.current.run(until: Date().addingTimeInterval(0.28)) } }
            RunLoop.current.run(until: Date().addingTimeInterval(1.0))
            if let sv = find(h3) {
                let img = sv.snapshot()
                if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: "/tmp/fm_shots/R3D_\(name).png")) }
            } else { XCTFail("no SCNView") }
        }
    }
}
