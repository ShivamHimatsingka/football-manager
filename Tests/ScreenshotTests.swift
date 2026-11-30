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
    func testAvatarCloseup() throws {
        try FileManager.default.createDirectory(atPath: "/tmp/fm_shots", withIntermediateDirectories: true)
        guard let kit = AvatarKit.shared else { return XCTFail("no avatar") }
        let scene = SCNScene(); scene.background.contents = NSColor(calibratedWhite: 0.25, alpha: 1)
        var x: CGFloat = -2.4
        for (i, (kit_a, skin, beard)) in [(0xC8102E, 0, 0), (0x034694, 2, 1), (0xFFFFFF, 4, 2), (0xFDB913, 5, 0), (0x6CABDD, 3, 1)].enumerated() {
            let inst = kit.instantiate(kitA: NSColor(calibratedRed: CGFloat((kit_a >> 16) & 255) / 255, green: CGFloat((kit_a >> 8) & 255) / 255, blue: CGFloat(kit_a & 255) / 255, alpha: 1), kitB: .white, skin: skin, hair: NSColor(calibratedRed: 0.2, green: 0.12, blue: 0.06, alpha: 1), beard: beard, bald: i == 3, boot: .black, height: 1.0, shirtTex: MatchPitch3D.shirtTexture(a: NSColor(calibratedRed: CGFloat((kit_a >> 16) & 255) / 255, green: CGFloat((kit_a >> 8) & 255) / 255, blue: CGFloat(kit_a & 255) / 255, alpha: 1), b: .white, style: i, gk: false), skinColor: NSColor(calibratedRed: CGFloat((AvatarPalette.skin[skin] >> 16) & 255) / 255, green: CGFloat((AvatarPalette.skin[skin] >> 8) & 255) / 255, blue: CGFloat(AvatarPalette.skin[skin] & 255) / 255, alpha: 1), number: 7 + i, surname: "Player", numColor: .white)
            inst.apply(thighL: 0.5 - Float(i) * 0.15, shinL: 0.1, thighR: -0.3, shinR: -0.9, armL: -0.4, foreL: -0.9, armR: 0.5, foreR: 0.3)
            inst.wrap.position = SCNVector3(x, 0, 0); scene.rootNode.addChildNode(inst.wrap); x += 1.2
        }
        let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera?.fieldOfView = 34; cam.position = SCNVector3(0, 1.1, 5.6); scene.rootNode.addChildNode(cam)
        let l = SCNNode(); l.light = SCNLight(); l.light?.type = .directional; l.light?.intensity = 1600; l.eulerAngles = SCNVector3(-0.6, 0.4, 0); scene.rootNode.addChildNode(l)
        let a = SCNNode(); a.light = SCNLight(); a.light?.type = .ambient; a.light?.intensity = 600; scene.rootNode.addChildNode(a)
        let v = SCNView(frame: NSRect(x: 0, y: 0, width: 1600, height: 900)); v.scene = scene; v.pointOfView = cam; v.antialiasingMode = .multisampling4X
        let win = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false); win.contentView = v; win.orderFrontRegardless()
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        let img = v.snapshot(); if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: "/tmp/fm_shots/avatar_closeup.png")) }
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
        for (name, mode) in [("broadcast", CamMode.broadcast), ("endzone", CamMode.endZone), ("tactical", CamMode.tactical), ("touchline", CamMode.touchline)] {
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
