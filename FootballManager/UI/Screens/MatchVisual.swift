import SwiftUI
import SceneKit

/// Normalised pitch coordinates: x 0...1 along the length (home attacks toward x = 1), y 0...1 across the width.
struct PitchPoint { var x: Double; var y: Double }

struct VisualPlayer: Identifiable { let id: Int; let name: String; let home: Bool; let gk: Bool; var pt: PitchPoint }

enum PitchLayout {
    static func compute(_ e: MatchEngine, time: Double) -> (players: [VisualPlayer], ball: PitchPoint) {
        var out: [VisualPlayer] = []
        let ballX = e.ballHome ? e.ballDepth : 1 - e.ballDepth
        let ballY = e.ballLat
        for home in [true, false] {
            let t = home ? e.home : e.away
            let attacking = (home == e.ballHome)
            let slots = t.tactics.slots
            let line = Double(t.tactics.defensiveLine - 3) * 0.015
            for (i, p) in t.pitch.enumerated() {
                let s: TacticSlot = (t.pitch.count == slots.count && i < slots.count) ? slots[i] : TacticSlot(pos: p.slotPos, x: p.slotPos.coord.x, y: p.slotPos.coord.y)
                var depth = 0.04 + s.y * 0.8 + line                 // own goal -> opposition
                // team shifts up when in possession, drops when defending, plus follows the ball
                let tilt = (e.ballDepth - 0.5) * (attacking ? 0.36 : 0.22)
                depth += (attacking ? tilt * (0.4 + s.y) : (home == e.ballHome ? 0 : -(0.5 - (1 - e.ballDepth)) * 0.25 * (0.6 + (1 - s.y))))
                if p.slotPos == .GK { depth = 0.03 + (attacking ? 0.06 : 0) }
                let lat = s.x + (ballY - s.x) * (p.slotPos == .GK ? 0.05 : 0.12)
                let jx = sin(time * 1.3 + Double(p.id % 11)) * 0.008, jy = cos(time * 1.1 + Double(p.id % 7)) * 0.01
                let ax = home ? depth : 1 - depth
                out.append(VisualPlayer(id: p.id, name: p.name, home: home, gk: p.slotPos == .GK, pt: PitchPoint(x: clamp(ax + jx, 0.01, 0.99), y: clamp(home ? lat + jy : 1 - lat + jy, 0.03, 0.97))))
            }
        }
        // the player nearest the ball on the attacking side carries it
        let carry = out.filter { $0.home == e.ballHome && !$0.gk }.min { hypot($0.pt.x - ballX, $0.pt.y - ballY) < hypot($1.pt.x - ballX, $1.pt.y - ballY) }
        var ball = PitchPoint(x: ballX, y: ballY)
        if let c = carry, e.flash == nil { ball = PitchPoint(x: c.pt.x + (e.ballHome ? 0.012 : -0.012), y: c.pt.y) }
        return (out, ball)
    }
}

struct MatchPitch2D: View {
    @ObservedObject var match: LiveMatch
    var body: some View {
        let e = match.engine
        let _ = match.tick
        let dur = max(0.15, min(0.9, match.store.settings.simSpeed * 0.95))
        TimelineView(.animation(minimumInterval: 1.0 / 20)) { tl in
            let lay = PitchLayout.compute(e, time: tl.date.timeIntervalSinceReferenceDate)
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                ZStack {
                    LandscapePitch()
                    ForEach(lay.players) { p in
                        let hc = match.store.w.club(p.home ? e.home.clubId : e.away.clubId)
                        VStack(spacing: 0) {
                            Circle().fill(p.gk ? Color.yellow : Theme.color(hc.colorA)).overlay(Circle().stroke(Theme.color(hc.colorB), lineWidth: 2)).frame(width: 15, height: 15).shadow(radius: 1.5)
                            Text(String(p.name.split(separator: " ").last ?? "").prefix(7)).font(.system(size: 8, weight: .semibold)).foregroundStyle(.white).shadow(radius: 1)
                        }.position(x: 12 + p.pt.x * (w - 24), y: 10 + p.pt.y * (h - 20)).animation(.linear(duration: dur), value: match.tick)
                    }
                    Circle().fill(.white).overlay(Circle().stroke(.black, lineWidth: 1)).frame(width: 9, height: 9).shadow(radius: 2)
                        .position(x: 12 + lay.ball.x * (w - 24), y: 10 + lay.ball.y * (h - 20)).animation(.easeOut(duration: dur * 0.8), value: match.tick)
                    if let f = e.flash, f == .goal || f == .penaltyGoal { Text("GOAL!").font(.system(size: 34, weight: .heavy)).foregroundStyle(.white).shadow(radius: 6).transition(.scale) }
                }
            }
        }
    }
}

struct LandscapePitch: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.12, green: 0.45, blue: 0.24), Color(red: 0.10, green: 0.40, blue: 0.21)], startPoint: .leading, endPoint: .trailing)
                HStack(spacing: 0) { ForEach(0..<12, id: \.self) { i in Rectangle().fill(i % 2 == 0 ? Color.white.opacity(0.035) : .clear) } }
                Path { p in
                    p.addRect(CGRect(x: 10, y: 8, width: w - 20, height: h - 16))
                    p.move(to: CGPoint(x: w / 2, y: 8)); p.addLine(to: CGPoint(x: w / 2, y: h - 8))
                    p.addEllipse(in: CGRect(x: w / 2 - h * 0.14, y: h / 2 - h * 0.14, width: h * 0.28, height: h * 0.28))
                    p.addRect(CGRect(x: 10, y: h * 0.2, width: w * 0.15, height: h * 0.6)); p.addRect(CGRect(x: w - 10 - w * 0.15, y: h * 0.2, width: w * 0.15, height: h * 0.6))
                    p.addRect(CGRect(x: 10, y: h * 0.36, width: w * 0.055, height: h * 0.28)); p.addRect(CGRect(x: w - 10 - w * 0.055, y: h * 0.36, width: w * 0.055, height: h * 0.28))
                }.stroke(Color.white.opacity(0.6), lineWidth: 1.2)
            }.clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

// MARK: - 3D

enum CamMode: Int, CaseIterable { case broadcast, endZone, tactical, free
    var label: String { ["Broadcast", "Behind goal", "Tactical", "Free orbit"][rawValue] }
}

final class Stage3D: NSObject, SCNSceneRendererDelegate {
    struct Runner { var node: SCNNode; var legL: SCNNode; var legR: SCNNode; var kneeL: SCNNode; var kneeR: SCNNode; var armL: SCNNode; var armR: SCNNode; var home: Bool; var phase: Double; var gk: Bool }
    var runners: [Int: Runner] = [:]
    var targets: [Int: SCNVector3] = [:]
    var ballNode = SCNNode(); var ballSpin = SCNNode(); var ballTarget = SCNVector3(0, 0.22, 0)
    var camNode = SCNNode(); var camMode = CamMode.broadcast
    var last: TimeInterval = 0
    var celebrate: Bool? = nil     // true = home team celebrating
    var ballHome = true
    var camX: CGFloat = 0
    let L = 105.0, W = 68.0
    func aim(_ p: SCNVector3) { camNode.look(at: p, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1)) }

    func renderer(_ r: SCNSceneRenderer, updateAtTime t: TimeInterval) {
        let dt = last == 0 ? 1.0 / 60 : min(0.05, t - last); last = t
        for (id, var run) in runners {
            guard let tgt = targets[id] else { continue }
            let pos = run.node.position
            let dx = tgt.x - pos.x, dz = tgt.z - pos.z
            let dist = sqrt(dx * dx + dz * dz)
            let speed = min(CGFloat(8.2), dist * 2.6)
            var moved = 0.0
            if dist > 0.02 { let step = min(dist, speed * CGFloat(dt)); run.node.position = SCNVector3(pos.x + dx / dist * step, 0, pos.z + dz / dist * step); moved = Double(step) / dt }
            // face movement, else the ball
            var heading = atan2(Double(dx), Double(dz))
            if moved < 0.6 { heading = atan2(Double(ballNode.position.x - pos.x), Double(ballNode.position.z - pos.z)) }
            var diff = heading - Double(run.node.eulerAngles.y)
            while diff > .pi { diff -= 2 * .pi }; while diff < -.pi { diff += 2 * .pi }
            run.node.eulerAngles.y += CGFloat(diff * min(1, dt * 8))
            // gait
            let amp = min(0.95, moved * 0.13)
            run.phase += moved * dt * 1.55
            let sw = sin(run.phase) * amp
            run.legL.eulerAngles.x = CGFloat(sw); run.legR.eulerAngles.x = CGFloat(-sw)
            run.kneeL.eulerAngles.x = CGFloat(max(0, -sw) * 1.1); run.kneeR.eulerAngles.x = CGFloat(max(0, sw) * 1.1)
            if let c = celebrate, c == run.home { run.armL.eulerAngles.x = CGFloat.pi * 0.95; run.armR.eulerAngles.x = CGFloat.pi * 0.95; run.node.position.y = CGFloat(abs(sin(t * 7)) * 0.18) }
            else { run.armL.eulerAngles.x = CGFloat(-sw * 0.7); run.armR.eulerAngles.x = CGFloat(sw * 0.7); run.node.position.y = CGFloat(abs(sin(run.phase)) * 0.035 * min(1, moved)) }
            runners[id] = run
        }
        // ball: roll toward target
        let bp = ballNode.position
        let bx = ballTarget.x - bp.x, bz = ballTarget.z - bp.z
        let bd = sqrt(bx * bx + bz * bz)
        if bd > 0.01 {
            let step = min(bd, CGFloat(26 * dt) + bd * 0.08)
            ballNode.position = SCNVector3(bp.x + bx / bd * step, ballTarget.y, bp.z + bz / bd * step)
            ballSpin.eulerAngles.x += bz / bd * step / 0.22; ballSpin.eulerAngles.z -= bx / bd * step / 0.22
        }
        // camera
        guard camMode != .free else { return }
        camX += (ballNode.position.x * 0.6 - camX) * CGFloat(min(1, dt * 1.6))
        let bpx = ballNode.position.x
        switch camMode {
        case .broadcast:
            camNode.position = SCNVector3(camX, 44, 66); aim(SCNVector3(camX * 0.95, 0, 5))
        case .endZone:
            let sign: CGFloat = ballHome ? -1 : 1
            camNode.position = SCNVector3(bpx + sign * 34, 11, ballNode.position.z * 0.4); aim(SCNVector3(bpx - sign * 20, 1, ballNode.position.z * 0.3))
        case .tactical:
            camNode.position = SCNVector3(camX * 0.4, 88, 0.1); aim(SCNVector3(camX * 0.4, 0, 0))
        case .free: break
        }
    }
}

struct MatchPitch3D: NSViewRepresentable {
    @ObservedObject var match: LiveMatch
    var camMode: CamMode = .broadcast
    func makeCoordinator() -> Stage3D { Stage3D() }
    static let L = 105.0, W = 68.0

    func makeNSView(context: Context) -> SCNView {
        let st = context.coordinator
        let v = SCNView(); let scene = SCNScene()
        v.scene = scene; v.delegate = st; v.isPlaying = true; v.rendersContinuously = true; v.preferredFramesPerSecond = 60
        v.antialiasingMode = .multisampling4X; v.backgroundColor = NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.06, alpha: 1)
        scene.background.contents = Self.skyTexture()
        scene.fogColor = NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.08, alpha: 1); scene.fogStartDistance = 130; scene.fogEndDistance = 330
        Self.buildPitch(scene); Self.buildStadium(scene, match: match)
        // lights
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional; sun.light?.intensity = 1500; sun.light?.color = NSColor(calibratedWhite: 0.97, alpha: 1)
        sun.light?.castsShadow = true; sun.light?.shadowMode = .deferred; sun.light?.shadowRadius = 4; sun.light?.shadowSampleCount = 8; sun.light?.shadowColor = NSColor(white: 0, alpha: 0.55)
        sun.light?.orthographicScale = 70; sun.light?.zFar = 200; sun.eulerAngles = SCNVector3(-1.15, 0.6, 0); sun.position = SCNVector3(0, 60, 0); scene.rootNode.addChildNode(sun)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 380; amb.light?.color = NSColor(calibratedRed: 0.55, green: 0.62, blue: 0.8, alpha: 1); scene.rootNode.addChildNode(amb)
        for (cx, cz) in [(-62.0, -46.0), (62.0, -46.0), (-62.0, 46.0), (62.0, 46.0)] {
            let sp = SCNNode(); sp.light = SCNLight(); sp.light?.type = .spot; sp.light?.intensity = 900; sp.light?.spotInnerAngle = 40; sp.light?.spotOuterAngle = 95
            sp.position = SCNVector3(cx, 38, cz); sp.look(at: SCNVector3(0, 0, 0)); scene.rootNode.addChildNode(sp)
        }
        // camera
        let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera?.zFar = 500; cam.camera?.zNear = 0.5; cam.camera?.fieldOfView = 36
        cam.camera?.wantsHDR = true; cam.camera?.bloomIntensity = 0.35; cam.camera?.bloomThreshold = 0.85; cam.camera?.bloomBlurRadius = 8
        cam.camera?.screenSpaceAmbientOcclusionIntensity = 0.6; cam.camera?.screenSpaceAmbientOcclusionRadius = 1.2; cam.camera?.vignettingIntensity = 0.35; cam.camera?.vignettingPower = 1.2
        cam.camera?.contrast = 0.1; cam.camera?.saturation = 1.1
        cam.position = SCNVector3(0, 30, 52); cam.look(at: SCNVector3(0, 0, 1)); scene.rootNode.addChildNode(cam); st.camNode = cam; v.pointOfView = cam
        // ball
        let ball = st.ballNode; let spin = st.ballSpin
        let sph = SCNSphere(radius: 0.22); sph.firstMaterial = Self.mat(NSColor.white, rough: 0.45); sph.firstMaterial?.diffuse.contents = Self.ballTexture()
        spin.geometry = sph; ball.addChildNode(spin); ball.position = SCNVector3(0, 0.22, 0); scene.rootNode.addChildNode(ball)
        return v
    }

    func updateNSView(_ v: SCNView, context: Context) {
        let st = context.coordinator
        let e = match.engine; let _ = match.tick
        guard let scene = v.scene else { return }
        st.camMode = camMode; v.allowsCameraControl = camMode == .free; st.ballHome = e.ballHome
        let lay = PitchLayout.compute(e, time: Date().timeIntervalSinceReferenceDate)
        let ids = Set(lay.players.map { $0.id })
        for (id, r) in st.runners where !ids.contains(id) { r.node.removeFromParentNode(); st.runners[id] = nil; st.targets[id] = nil }
        let w = match.store.w
        for p in lay.players {
            let target = SCNVector3((p.pt.x - 0.5) * Self.L, 0, (p.pt.y - 0.5) * Self.W)
            if st.runners[p.id] == nil, let real = w.players[p.id] {
                let club = w.club(p.home ? e.home.clubId : e.away.clubId)
                var r = Self.makeRunner(real, club: club, home: p.home, gk: p.gk)
                r.node.position = target; scene.rootNode.addChildNode(r.node); st.runners[p.id] = r
            }
            st.targets[p.id] = target
        }
        let goal = e.flash == .goal || e.flash == .penaltyGoal
        st.ballTarget = SCNVector3((lay.ball.x - 0.5) * Self.L, goal ? 0.9 : 0.22, (lay.ball.y - 0.5) * Self.W)
        st.celebrate = goal ? e.ballHome : nil
    }

    // MARK: builders

    static func mat(_ c: Any, rough: CGFloat = 0.7, metal: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.diffuse.contents = c; m.roughness.contents = rough; m.metalness.contents = metal; return m
    }
    static func ns(_ hex: Int) -> NSColor { NSColor(calibratedRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }

    static func makeRunner(_ p: Player, club: Club, home: Bool, gk: Bool) -> Stage3D.Runner {
        let skin = ns(AvatarPalette.skin[clamp(p.look.skin, 0, 5)])
        let hairC = ns(AvatarPalette.hair[clamp(p.look.hairColor, 0, 5)])
        let kitA = gk ? NSColor(calibratedRed: 0.95, green: 0.8, blue: 0.1, alpha: 1) : ns(club.colorA)
        let kitB = ns(club.colorB)
        let shorts = gk ? NSColor(calibratedWhite: 0.15, alpha: 1) : kitB
        let root = SCNNode(); let body = SCNNode(); root.addChildNode(body)
        func cap(_ r: CGFloat, _ h: CGFloat, _ m: SCNMaterial) -> SCNNode { let g = SCNCapsule(capRadius: r, height: h); g.firstMaterial = m; return SCNNode(geometry: g) }
        // torso (kit) with number on the back
        let torso = cap(0.185, 0.62, mat(kitA, rough: 0.85)); torso.position = SCNVector3(0, 1.3, 0); torso.scale = SCNVector3(1, 1, 0.62); body.addChildNode(torso)
        let num = SCNPlane(width: 0.3, height: 0.3); num.firstMaterial = mat(numberImage(p.shirt, color: kitB), rough: 1); num.firstMaterial?.transparencyMode = .aOne
        let numNode = SCNNode(geometry: num); numNode.position = SCNVector3(0, 1.32, -0.125); numNode.eulerAngles.y = .pi; body.addChildNode(numNode)
        let pelvis = cap(0.18, 0.3, mat(shorts, rough: 0.85)); pelvis.position = SCNVector3(0, 0.98, 0); pelvis.scale = SCNVector3(1, 1, 0.65); body.addChildNode(pelvis)
        // legs: hip pivot -> thigh -> knee pivot -> shin -> boot
        func leg(_ x: CGFloat) -> (SCNNode, SCNNode) {
            let hip = SCNNode(); hip.position = SCNVector3(x, 0.92, 0)
            let thigh = cap(0.082, 0.46, mat(skin, rough: 0.8)); thigh.position = SCNVector3(0, -0.22, 0); hip.addChildNode(thigh)
            let knee = SCNNode(); knee.position = SCNVector3(0, -0.44, 0); hip.addChildNode(knee)
            let shin = cap(0.07, 0.44, mat(kitA, rough: 0.9)); shin.position = SCNVector3(0, -0.21, 0); knee.addChildNode(shin)
            let boot = SCNBox(width: 0.11, height: 0.08, length: 0.27, chamferRadius: 0.03); boot.firstMaterial = mat(NSColor(calibratedWhite: 0.07, alpha: 1), rough: 0.5)
            let bn = SCNNode(geometry: boot); bn.position = SCNVector3(0, -0.44, 0.06); knee.addChildNode(bn)
            body.addChildNode(hip); return (hip, knee)
        }
        let (lL, kL) = leg(-0.1), (lR, kR) = leg(0.1)
        // arms
        func arm(_ x: CGFloat) -> SCNNode {
            let sh = SCNNode(); sh.position = SCNVector3(x, 1.5, 0)
            let up = cap(0.055, 0.5, mat(kitA, rough: 0.85)); up.position = SCNVector3(0, -0.22, 0); sh.addChildNode(up)
            let hand = SCNSphere(radius: 0.055); hand.firstMaterial = mat(gk ? NSColor.orange : skin, rough: 0.7)
            let hn = SCNNode(geometry: hand); hn.position = SCNVector3(0, -0.5, 0); sh.addChildNode(hn)
            body.addChildNode(sh); return sh
        }
        let aL = arm(-0.26), aR = arm(0.26)
        // head, hair, beard
        let neck = cap(0.05, 0.12, mat(skin)); neck.position = SCNVector3(0, 1.58, 0); body.addChildNode(neck)
        let head = SCNSphere(radius: 0.115); head.firstMaterial = mat(skin, rough: 0.65)
        let hn = SCNNode(geometry: head); hn.position = SCNVector3(0, 1.74, 0); hn.scale = SCNVector3(0.92, 1.08, 1); body.addChildNode(hn)
        for sx: CGFloat in [-1, 1] { let ear = SCNSphere(radius: 0.025); ear.firstMaterial = mat(skin); let en = SCNNode(geometry: ear); en.position = SCNVector3(sx * 0.105, 1.74, 0); body.addChildNode(en) }
        let face = SCNNode(); face.position = SCNVector3(0, 1.75, 0.1); body.addChildNode(face)
        for sx: CGFloat in [-1, 1] { let eye = SCNSphere(radius: 0.012); eye.firstMaterial = mat(NSColor.black, rough: 0.3); let en = SCNNode(geometry: eye); en.position = SCNVector3(sx * 0.04, 0.02, 0.012); face.addChildNode(en) }
        let st = p.look.hairStyle
        if st != 0 {
            let big = st == 4 ? 1.45 : (st == 3 ? 1.22 : 1.0)
            let hair = SCNSphere(radius: 0.12 * big); hair.firstMaterial = mat(hairC, rough: 0.9)
            let hnode = SCNNode(geometry: hair); hnode.position = SCNVector3(0, 1.79 + (st == 4 ? 0.02 : 0), -0.012); hnode.scale = SCNVector3(0.98, st == 2 ? 0.7 : (st == 5 ? 0.95 : 0.8), 1.02); body.addChildNode(hnode)
            if st == 5 { let tail = cap(0.05, 0.28, mat(hairC)); tail.position = SCNVector3(0, 1.68, -0.12); body.addChildNode(tail) }
            if st == 6 { let bun = SCNSphere(radius: 0.05); bun.firstMaterial = mat(hairC); let bn = SCNNode(geometry: bun); bn.position = SCNVector3(0, 1.9, -0.04); body.addChildNode(bn) }
        }
        if p.look.beard > 0 { let b = SCNSphere(radius: 0.085); b.firstMaterial = mat(hairC.withAlphaComponent(p.look.beard == 1 ? 0.55 : 1), rough: 0.95); let bn = SCNNode(geometry: b); bn.position = SCNVector3(0, 1.69, 0.045); bn.scale = SCNVector3(1, 0.8, 0.85); body.addChildNode(bn) }
        return Stage3D.Runner(node: root, legL: lL, legR: lR, kneeL: kL, kneeR: kR, armL: aL, armR: aR, home: home, phase: Double(p.id % 13), gk: gk)
    }

    static func buildPitch(_ scene: SCNScene) {
        let g = SCNPlane(width: 300, height: 220); g.firstMaterial = mat(NSColor(calibratedRed: 0.04, green: 0.11, blue: 0.05, alpha: 1), rough: 1)
        let gn = SCNNode(geometry: g); gn.eulerAngles.x = -.pi / 2; gn.position.y = -0.02; scene.rootNode.addChildNode(gn)
        let pitch = SCNPlane(width: L + 8, height: W + 8)
        let m = mat(pitchTexture(), rough: 0.95); m.diffuse.wrapS = .clamp; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 8
        pitch.firstMaterial = m
        let pn = SCNNode(geometry: pitch); pn.eulerAngles.x = -.pi / 2; scene.rootNode.addChildNode(pn)
        // goals with nets
        for sx in [-1.0, 1.0] {
            let frame = SCNNode(); frame.position = SCNVector3(sx * L / 2, 0, 0)
            let white = mat(NSColor.white, rough: 0.3, metal: 0.2)
            for z in [-3.66, 3.66] { let post = SCNCylinder(radius: 0.06, height: 2.44); post.firstMaterial = white; let n = SCNNode(geometry: post); n.position = SCNVector3(0, 1.22, z); frame.addChildNode(n) }
            let bar = SCNCylinder(radius: 0.06, height: 7.32); bar.firstMaterial = white; let bn = SCNNode(geometry: bar); bn.eulerAngles.x = .pi / 2; bn.position = SCNVector3(0, 2.44, 0); frame.addChildNode(bn)
            let netM = SCNMaterial(); netM.diffuse.contents = netTexture(); netM.isDoubleSided = true; netM.transparencyMode = .aOne; netM.lightingModel = .constant
            let back = SCNPlane(width: 7.32, height: 2.44); back.firstMaterial = netM; let bkn = SCNNode(geometry: back); bkn.eulerAngles.y = .pi / 2; bkn.position = SCNVector3(sx * 2.0, 1.22, 0); frame.addChildNode(bkn)
            for z in [-3.66, 3.66] { let side = SCNPlane(width: 2.0, height: 2.44); side.firstMaterial = netM; let sn = SCNNode(geometry: side); sn.position = SCNVector3(sx * 1.0, 1.22, z); frame.addChildNode(sn) }
            let top = SCNPlane(width: 2.0, height: 7.32); top.firstMaterial = netM; let tn = SCNNode(geometry: top); tn.eulerAngles.x = -.pi / 2; tn.position = SCNVector3(sx * 1.0, 2.44, 0); frame.addChildNode(tn)
            scene.rootNode.addChildNode(frame)
        }
        // corner flags
        for (x, z) in [(-52.5, -34.0), (52.5, -34.0), (-52.5, 34.0), (52.5, 34.0)] {
            let pole = SCNCylinder(radius: 0.015, height: 1.5); pole.firstMaterial = mat(NSColor.white); let pn2 = SCNNode(geometry: pole); pn2.position = SCNVector3(x, 0.75, z); scene.rootNode.addChildNode(pn2)
            let flag = SCNPlane(width: 0.35, height: 0.25); flag.firstMaterial = mat(NSColor.yellow); flag.firstMaterial?.isDoubleSided = true; let fn = SCNNode(geometry: flag); fn.position = SCNVector3(x + 0.18, 1.35, z); scene.rootNode.addChildNode(fn)
        }
    }

    static func buildStadium(_ scene: SCNScene, match: LiveMatch) {
        let crowd = crowdTexture()
        let concrete = mat(NSColor(calibratedWhite: 0.28, alpha: 1), rough: 0.9)
        // stands: 4 tiers on each long side, 3 on ends
        func tier(_ cx: CGFloat, _ cz: CGFloat, _ lx: CGFloat, _ lz: CGFloat, _ h: CGFloat) {
            let b = SCNBox(width: lx, height: h, length: lz, chamferRadius: 0)
            let cm = mat(crowd, rough: 1); cm.diffuse.wrapS = .repeat; cm.diffuse.wrapT = .repeat; cm.diffuse.contentsTransform = SCNMatrix4MakeScale(max(1, lx / 12), max(1, h / 3), 1); cm.emission.contents = crowd; cm.emission.intensity = 0.12
            b.materials = [cm, cm, cm, cm, concrete, concrete]
            let n = SCNNode(geometry: b); n.position = SCNVector3(cx, h / 2, cz); scene.rootNode.addChildNode(n)
        }
        let hl = L / 2 + 6, hw = W / 2 + 6
        for i in 0..<5 {
            let f = CGFloat(i)
            tier(0, -(hw + 3 + f * 3.4), 150 + f * 6, 3.4, 3 + f * 2.6)
            tier(0, (hw + 3 + f * 3.4), 150 + f * 6, 3.4, 3 + f * 2.6)
        }
        for i in 0..<4 {
            let f = CGFloat(i)
            tier(-(hl + 6 + f * 3.4), 0, 3.4, 90 + f * 8, 3 + f * 2.6)
            tier((hl + 6 + f * 3.4), 0, 3.4, 90 + f * 8, 3 + f * 2.6)
        }
        // roofs
        for sz in [-1.0] { let r = SCNBox(width: 170, height: 0.6, length: 20, chamferRadius: 0); r.firstMaterial = mat(NSColor(calibratedWhite: 0.14, alpha: 1), rough: 0.6, metal: 0.4); let rn = SCNNode(geometry: r); rn.position = SCNVector3(0, 21, CGFloat(sz) * (hw + 14)); rn.eulerAngles.x = CGFloat(sz) * 0.05; scene.rootNode.addChildNode(rn) }
        // advertising boards
        let club = match.store.w.club(match.engine.home.clubId)
        let ad = adTexture(club.name.uppercased(), a: ns(club.colorA), b: ns(club.colorB))
        let adM = SCNMaterial(); adM.diffuse.contents = ad; adM.emission.contents = ad; adM.emission.intensity = 0.8; adM.lightingModel = .constant
        for sz in [-1.0, 1.0] { let b = SCNBox(width: L + 4, height: 0.9, length: 0.15, chamferRadius: 0); b.firstMaterial = adM; let n = SCNNode(geometry: b); n.position = SCNVector3(0, 0.45, CGFloat(sz) * (W / 2 + 4.2)); n.eulerAngles.y = sz > 0 ? .pi : 0; scene.rootNode.addChildNode(n) }
        for sx in [-1.0, 1.0] { let b = SCNBox(width: W + 4, height: 0.9, length: 0.15, chamferRadius: 0); b.firstMaterial = adM; let n = SCNNode(geometry: b); n.position = SCNVector3(CGFloat(sx) * (L / 2 + 5.0), 0.45, 0); n.eulerAngles.y = sx > 0 ? -.pi / 2 : .pi / 2; scene.rootNode.addChildNode(n) }
        // floodlight pylons
        for (x, z) in [(-62.0, -46.0), (62.0, -46.0), (-62.0, 46.0), (62.0, 46.0)] {
            let pole = SCNCylinder(radius: 0.5, height: 40); pole.firstMaterial = concrete; let pn = SCNNode(geometry: pole); pn.position = SCNVector3(x, 20, z); scene.rootNode.addChildNode(pn)
            let panel = SCNBox(width: 7, height: 4, length: 0.5, chamferRadius: 0); let pm = SCNMaterial(); pm.diffuse.contents = NSColor.white; pm.emission.contents = NSColor(calibratedWhite: 1, alpha: 1); pm.emission.intensity = 3; pm.lightingModel = .constant; panel.firstMaterial = pm
            let pnl = SCNNode(geometry: panel); pnl.position = SCNVector3(x, 40, z); pnl.look(at: SCNVector3(0, 0, 0)); scene.rootNode.addChildNode(pnl)
        }
    }

    // MARK: textures

    static func pitchTexture() -> NSImage {
        let s = CGSize(width: 3072, height: 2000)
        return NSImage(size: s, flipped: false) { r in
            let m: CGFloat = 130, ppm = (s.width - 2 * m) / 105
            let stripes = 16
            for i in 0..<stripes { (i % 2 == 0 ? NSColor(calibratedRed: 0.17, green: 0.50, blue: 0.22, alpha: 1) : NSColor(calibratedRed: 0.13, green: 0.43, blue: 0.19, alpha: 1)).setFill(); NSRect(x: CGFloat(i) * s.width / CGFloat(stripes), y: 0, width: s.width / CGFloat(stripes) + 1, height: s.height).fill() }
            var g = SystemRandomNumberGenerator()
            for _ in 0..<60000 { let a = CGFloat.random(in: 0.02...0.08, using: &g); (Bool.random(using: &g) ? NSColor.white : NSColor.black).withAlphaComponent(a).setFill(); NSRect(x: CGFloat.random(in: 0...s.width, using: &g), y: CGFloat.random(in: 0...s.height, using: &g), width: 3, height: 3).fill() }
            NSColor.white.withAlphaComponent(0.92).setStroke()
            let p = NSBezierPath(); p.lineWidth = 0.12 * ppm
            p.append(NSBezierPath(rect: NSRect(x: m, y: m, width: s.width - 2 * m, height: s.height - 2 * m)))
            p.move(to: NSPoint(x: s.width / 2, y: m)); p.line(to: NSPoint(x: s.width / 2, y: s.height - m))
            p.append(NSBezierPath(ovalIn: NSRect(x: s.width / 2 - 9.15 * ppm, y: s.height / 2 - 9.15 * ppm, width: 18.3 * ppm, height: 18.3 * ppm)))
            for left in [true, false] {
                let bw = 16.5 * ppm, bh = 40.3 * ppm, gw = 5.5 * ppm, gh = 18.3 * ppm
                p.append(NSBezierPath(rect: NSRect(x: left ? m : s.width - m - bw, y: s.height / 2 - bh / 2, width: bw, height: bh)))
                p.append(NSBezierPath(rect: NSRect(x: left ? m : s.width - m - gw, y: s.height / 2 - gh / 2, width: gw, height: gh)))
                let spot = NSBezierPath(ovalIn: NSRect(x: (left ? m + 11 * ppm : s.width - m - 11 * ppm) - 0.15 * ppm, y: s.height / 2 - 0.15 * ppm, width: 0.3 * ppm, height: 0.3 * ppm)); NSColor.white.setFill(); spot.fill()
                let arc = NSBezierPath(); arc.appendArc(withCenter: NSPoint(x: left ? m + 11 * ppm : s.width - m - 11 * ppm, y: s.height / 2), radius: 9.15 * ppm, startAngle: left ? -53 : 127, endAngle: left ? 53 : 233); arc.lineWidth = 0.12 * ppm; arc.stroke()
            }
            p.stroke(); return true
        }
    }
    static func crowdTexture() -> NSImage {
        let s = CGSize(width: 512, height: 256)
        return NSImage(size: s, flipped: false) { _ in
            NSColor(calibratedWhite: 0.1, alpha: 1).setFill(); NSRect(origin: .zero, size: s).fill()
            let cols: [NSColor] = [.systemRed, .white, NSColor(calibratedRed: 0.1, green: 0.2, blue: 0.5, alpha: 1), NSColor(calibratedWhite: 0.35, alpha: 1), .systemYellow, NSColor(calibratedWhite: 0.6, alpha: 1)]
            for _ in 0..<2600 { cols.randomElement()!.withAlphaComponent(CGFloat.random(in: 0.55...1)).setFill(); NSRect(x: CGFloat.random(in: 0...s.width), y: CGFloat.random(in: 0...s.height), width: 4, height: 6).fill() }
            return true
        }
    }
    static func skyTexture() -> NSImage {
        NSImage(size: CGSize(width: 16, height: 256), flipped: false) { r in
            NSGradient(colors: [NSColor(calibratedRed: 0.01, green: 0.02, blue: 0.05, alpha: 1), NSColor(calibratedRed: 0.05, green: 0.09, blue: 0.18, alpha: 1)])?.draw(in: r, angle: 90); return true
        }
    }
    static func ballTexture() -> NSImage {
        let s = CGSize(width: 256, height: 128)
        return NSImage(size: s, flipped: false) { _ in
            NSColor.white.setFill(); NSRect(origin: .zero, size: s).fill(); NSColor(calibratedWhite: 0.1, alpha: 1).setFill()
            for (x, y) in [(40.0, 64.0), (128.0, 30.0), (128.0, 100.0), (210.0, 64.0), (85.0, 100.0), (170.0, 100.0), (85.0, 28.0), (170.0, 28.0)] {
                let p = NSBezierPath(); for k in 0..<5 { let a = CGFloat(k) * 2 * .pi / 5 - .pi / 2; let pt = NSPoint(x: x + cos(a) * 16, y: y + sin(a) * 16); k == 0 ? p.move(to: pt) : p.line(to: pt) }; p.close(); p.fill()
            }
            return true
        }
    }
    static func netTexture() -> NSImage {
        let s = CGSize(width: 128, height: 128)
        return NSImage(size: s, flipped: false) { _ in
            NSColor.clear.setFill(); NSRect(origin: .zero, size: s).fill(); NSColor.white.withAlphaComponent(0.55).setStroke()
            let p = NSBezierPath(); p.lineWidth = 1.2
            for i in stride(from: 0, through: 128, by: 16) { p.move(to: NSPoint(x: i, y: 0)); p.line(to: NSPoint(x: i, y: 128)); p.move(to: NSPoint(x: 0, y: i)); p.line(to: NSPoint(x: 128, y: i)) }
            p.stroke(); return true
        }
    }
    static func adTexture(_ text: String, a: NSColor, b: NSColor) -> NSImage {
        let s = CGSize(width: 2048, height: 64)
        return NSImage(size: s, flipped: false) { _ in
            a.setFill(); NSRect(origin: .zero, size: s).fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 36, weight: .heavy), .foregroundColor: b]
            var x: CGFloat = 20
            while x < s.width { let str = NSAttributedString(string: text + "   •   ", attributes: attrs); str.draw(at: NSPoint(x: x, y: 12)); x += str.size().width }
            return true
        }
    }
    static func numberImage(_ n: Int, color: NSColor) -> NSImage {
        let s = CGSize(width: 128, height: 128)
        return NSImage(size: s, flipped: false) { _ in
            NSColor.clear.setFill(); NSRect(origin: .zero, size: s).fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 96, weight: .black), .foregroundColor: color]
            let str = NSAttributedString(string: "\(n)", attributes: attrs); let sz = str.size()
            str.draw(at: NSPoint(x: (s.width - sz.width) / 2, y: (s.height - sz.height) / 2)); return true
        }
    }
}

struct MatchVisualPanel: View {
    @ObservedObject var match: LiveMatch
    @Binding var expanded: Bool
    @State private var mode = 0
    @State private var cam = CamMode.broadcast
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group { if mode == 0 { MatchPitch2D(match: match) } else { MatchPitch3D(match: match, camMode: cam).clipShape(RoundedRectangle(cornerRadius: 6)) } }
            HStack(spacing: 6) {
                if mode == 1 { Picker("", selection: $cam) { ForEach(CamMode.allCases, id: \.rawValue) { Text($0.label).tag($0) } }.frame(width: 130).labelsHidden() }
                Picker("", selection: $mode) { Text("2D").tag(0); Text("3D").tag(1) }.pickerStyle(.segmented).frame(width: 90)
                Button { expanded.toggle() } label: { Image(systemName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }.help(expanded ? "Shrink" : "Expand")
            }.padding(8)
        }
    }
}
