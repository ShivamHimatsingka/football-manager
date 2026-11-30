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

enum CamMode: Int, CaseIterable { case broadcast, endZone, tactical, free, touchline
    var label: String { ["Broadcast", "Behind goal", "Tactical", "Free orbit", "Touchline"][rawValue] }
}

final class Stage3D: NSObject, SCNSceneRendererDelegate {
    struct Runner { var node: SCNNode; var body: SCNNode; var legL: SCNNode; var legR: SCNNode; var kneeL: SCNNode; var kneeR: SCNNode; var armL: SCNNode; var armR: SCNNode; var elbL: SCNNode; var elbR: SCNNode; var home: Bool; var phase: Double; var gk: Bool; var vx: CGFloat = 0; var vz: CGFloat = 0; var kick: Double = 1; var mIdle = 0.0; var mWalk = 0.0; var mRun = 0.0; var avatar: AvatarKit.Instance? = nil; var mode = 0; var posed = false; var flagNode: SCNNode? = nil; var flagHand: SCNNode? = nil; var model = false; var clip = ""; var charRoot: SCNNode? = nil; var dive: Double = 1 }
    var runners: [Int: Runner] = [:]
    var targets: [Int: SCNVector3] = [:]
    var ballNode = SCNNode(); var ballSpin = SCNNode(); var ballTarget = SCNVector3(0, 0.22, 0)
    var camNode = SCNNode(); var camMode = CamMode.broadcast
    var last: TimeInterval = 0
    var celebrate: Bool? = nil
    var ballHome = true
    var camX: CGFloat = 0
    var scorerId = -1
    var carrierId = -1
    var kickReq = false
    var shotUp = false
    var crowdStrips: [(SCNMaterial, Int, Int, Int, Int, Int)] = []
    var staffBase: [Int: SCNVector3] = [:]
    var flagUntil: [Int: TimeInterval] = [:]
    var lastOffsideKey = ""
    var goalCamUntil: TimeInterval = 0
    var lastGoalKey = ""
    var scene: SCNScene?
    let L = 105.0, W = 68.0
    func aim(_ p: SCNVector3) { camNode.look(at: p, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1)) }

    static let dotImage: NSImage = NSImage(size: NSSize(width: 32, height: 32), flipped: false) { r in NSColor.white.setFill(); NSBezierPath(ovalIn: r.insetBy(dx: 2, dy: 2)).fill(); return true }
    static let flakeImage: NSImage = NSImage(size: NSSize(width: 24, height: 12), flipped: false) { r in NSColor.white.setFill(); NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: 1.5, yRadius: 1.5).fill(); return true }
    /// Small fluttering paper flakes raining over the celebration, not a burst of blocks.
    func confetti(at p: SCNVector3, colors: [NSColor]) {
        guard let scene = scene else { return }
        for c in colors + [NSColor(calibratedRed: 1, green: 0.85, blue: 0.2, alpha: 1)] {
            let ps = SCNParticleSystem(); ps.birthRate = 70; ps.emissionDuration = 2.0; ps.loops = false; ps.particleLifeSpan = 4.5; ps.particleLifeSpanVariation = 1.5
            ps.particleSize = 0.032; ps.particleSizeVariation = 0.012; ps.particleImage = Stage3D.flakeImage; ps.particleColor = c; ps.particleColorVariation = SCNVector4(0.08, 0.08, 0.08, 0)
            ps.particleVelocity = 2.2; ps.particleVelocityVariation = 1.5; ps.acceleration = SCNVector3(0.3, -0.9, 0.2); ps.dampingFactor = 1.1
            ps.particleAngularVelocity = 120; ps.particleAngularVelocityVariation = 360;
            ps.emitterShape = SCNBox(width: 14, height: 0.2, length: 14, chamferRadius: 0); ps.spreadingAngle = 180; ps.emittingDirection = SCNVector3(0, -1, 0)
            ps.isAffectedByGravity = false; ps.blendMode = .alpha; ps.isLightingEnabled = false; ps.particleIntensity = 1
            let n = SCNNode(); n.position = SCNVector3(p.x, 7.5, p.z); n.addParticleSystem(ps); scene.rootNode.addChildNode(n)
            n.runAction(.sequence([.wait(duration: 9), .removeFromParentNode()]))
        }
    }

    func renderer(_ r: SCNSceneRenderer, updateAtTime t: TimeInterval) {
        let dt = last == 0 ? 1.0 / 60 : min(0.05, t - last); last = t
        for (id, var run) in runners {
            if (run.mode == 2 || run.mode == 4), let b = staffBase[id] {
                let amp: CGFloat = run.mode == 2 ? 5 : 8
                targets[id] = SCNVector3(b.x + CGFloat(sin(t * (run.mode == 2 ? 0.2 : 0.38) + Double(id))) * amp, 0, b.z)
            }
            if run.mode == 1 {                      // substitute seated on the bench
                run.node.eulerAngles.y = 0; run.body.eulerAngles.x = CGFloat(0.1 + sin(t * 0.7 + Double(id)) * 0.02)
                if !run.posed, let av = run.avatar { av.apply(thighL: 1.5, shinL: 0.0, thighR: 1.5, shinR: 0.0, armL: 0.55, foreL: 1.2, armR: 0.55, foreR: 1.2); run.posed = true }
                runners[id] = run; continue
            }
            guard let tgt = targets[id] else { continue }
            let pos = run.node.position
            let dx = tgt.x - pos.x, dz = tgt.z - pos.z
            let dist = sqrt(dx * dx + dz * dz)
            // desired speed: walk / jog / sprint depending on how far there is to go
            let maxV: CGFloat = dist > 14 ? 8.2 : (dist > 5 ? 5.4 : (dist > 1.2 ? 2.6 : 0.8))
            let want = dist > 0.05 ? min(maxV, dist * 2.4) : 0
            let dvx = (dist > 0.05 ? dx / dist * want : 0) - run.vx, dvz = (dist > 0.05 ? dz / dist * want : 0) - run.vz
            let dv = sqrt(dvx * dvx + dvz * dvz), maxDv = CGFloat(5.5 * dt)      // limited acceleration = inertia
            if dv > maxDv { run.vx += dvx / dv * maxDv; run.vz += dvz / dv * maxDv } else { run.vx += dvx; run.vz += dvz }
            run.node.position = SCNVector3(pos.x + run.vx * CGFloat(dt), 0, pos.z + run.vz * CGFloat(dt))
            let moved = Double(sqrt(run.vx * run.vx + run.vz * run.vz))
            var heading = atan2(Double(run.vx), Double(run.vz))
            if moved < 0.6 { heading = atan2(Double(ballNode.position.x - pos.x), Double(ballNode.position.z - pos.z)) }
            var diff = heading - Double(run.node.eulerAngles.y)
            while diff > .pi { diff -= 2 * .pi }; while diff < -.pi { diff += 2 * .pi }
            run.node.eulerAngles.y += CGFloat(diff * min(1, dt * 8))
            if run.model, let cr = run.charRoot {
                var want = moved < 0.4 ? "idle" : (moved < 2.4 ? "walk" : (moved < 5.4 ? "jog" : "run"))
                if kickReq && id == carrierId { run.kick = 0 }
                if run.kick < 1 { run.kick += dt / 0.9; want = "kick" }
                if let c = celebrate, c == run.home { want = "celebrate" }
                if want != run.clip, cr.animationPlayer(forKey: want) != nil {
                    cr.animationPlayer(forKey: run.clip)?.stop(withBlendOutDuration: 0.25)
                    cr.animationPlayer(forKey: want)?.play(); run.clip = want
                }
                cr.animationPlayer(forKey: run.clip)?.speed = run.clip == "run" ? max(0.7, CGFloat(moved / 6.5)) : (run.clip == "jog" ? max(0.7, CGFloat(moved / 3.8)) : (run.clip == "walk" ? max(0.7, CGFloat(moved / 1.5)) : 1))
                run.body.eulerAngles.x = CGFloat(min(0.12, moved * 0.015))
                runners[id] = run
                continue
            }
            let amp = min(1.0, moved * 0.14)
            run.phase += moved * dt * (1.2 + min(moved, 8) * 0.12)
            let sw = sin(run.phase) * amp, cw = cos(run.phase) * amp
            run.legL.eulerAngles.x = CGFloat(sw); run.legR.eulerAngles.x = CGFloat(-sw)
            run.kneeL.eulerAngles.x = CGFloat(max(0, -cw * 0.4 - sw * 0.9) * 1.1 * min(1, amp * 1.4)); run.kneeR.eulerAngles.x = CGFloat(max(0, cw * 0.4 + sw * 0.9) * 1.1 * min(1, amp * 1.4))
            if kickReq && id == carrierId { run.kick = 0 }
            if run.kick < 1 { run.kick += dt / 0.55; let k = run.kick; run.legR.eulerAngles.x = CGFloat(k < 0.35 ? -1.0 * (k / 0.35) : -1.0 + 2.9 * ((k - 0.35) / 0.65) * (1 - (k - 0.35) / 1.3)); run.kneeR.eulerAngles.x = CGFloat(k < 0.35 ? 1.2 * (k / 0.35) : 1.2 * (1 - (k - 0.35) / 0.65)); run.armL.eulerAngles.x = CGFloat(0.8) }
            run.body.eulerAngles.x = CGFloat(min(0.22, moved * 0.028))            // forward lean when running
            run.body.eulerAngles.z = CGFloat(sin(run.phase) * 0.035 * min(1, moved / 3))   // hips sway side to side
            if moved < 0.4 { run.body.position.y = CGFloat(sin(t * 1.8 + Double(id)) * 0.006); run.armL.eulerAngles.z = CGFloat(0.06 + sin(t * 1.8) * 0.01); run.armR.eulerAngles.z = CGFloat(-0.06 - sin(t * 1.8) * 0.01) } else { run.armL.eulerAngles.z = CGFloat(0.12); run.armR.eulerAngles.z = CGFloat(-0.12) }
            run.body.position.y = CGFloat(abs(sin(run.phase)) * 0.05 * min(1, moved))
            if let c = celebrate, c == run.home { run.armL.eulerAngles.x = CGFloat.pi * 0.95; run.armR.eulerAngles.x = CGFloat.pi * 0.95; run.elbL.eulerAngles.x = 0; run.elbR.eulerAngles.x = 0; run.node.position.y = CGFloat(abs(sin(t * 7 + Double(id % 5))) * 0.22) }
            else { run.armL.eulerAngles.x = CGFloat(-sw * 0.85); run.armR.eulerAngles.x = CGFloat(sw * 0.85); run.elbL.eulerAngles.x = CGFloat(-0.5 - amp * 0.7); run.elbR.eulerAngles.x = CGFloat(-0.5 - amp * 0.7); run.node.position.y = 0 }
            if let rig = MocapRig.shared {      // real motion-capture locomotion retargeted onto the player
                func sstep(_ x: Double, _ a: Double, _ b: Double) -> Double { let u = min(1, max(0, (x - a) / (b - a))); return u * u * (3 - 2 * u) }
                run.mIdle += dt; run.mWalk += dt * min(1.8, max(0.5, moved / 1.35)); run.mRun += dt * min(2.0, max(0.5, moved / 4.4))
                let wRun = sstep(moved, 2.4, 4.0), wWalk = sstep(moved, 0.3, 0.9) * (1 - wRun), wIdle = max(0, 1 - wWalk - wRun)
                var pose = MocapRig.Pose()
                if wIdle > 0.01 { pose = pose + rig.pose("idle", Float(run.mIdle)) * Float(wIdle) }
                if wWalk > 0.01 { pose = pose + rig.pose("walk", Float(run.mWalk)) * Float(wWalk) }
                if wRun > 0.01 { pose = pose + rig.pose("run", Float(run.mRun)) * Float(wRun) }
                run.legL.eulerAngles.x = CGFloat(-pose.thighL); run.kneeL.eulerAngles.x = CGFloat(max(0, pose.thighL - pose.shinL))
                run.legR.eulerAngles.x = CGFloat(-pose.thighR); run.kneeR.eulerAngles.x = CGFloat(max(0, pose.thighR - pose.shinR))
                run.armL.eulerAngles.x = CGFloat(-pose.armL); run.elbL.eulerAngles.x = CGFloat(min(0, -(pose.foreL - pose.armL)))
                run.armR.eulerAngles.x = CGFloat(-pose.armR); run.elbR.eulerAngles.x = CGFloat(min(0, -(pose.foreR - pose.armR)))
                run.body.eulerAngles.x = CGFloat(max(-0.1, min(0.4, pose.lean))); run.body.position.y = CGFloat(pose.bob)
                run.armL.eulerAngles.z = CGFloat(0.1); run.armR.eulerAngles.z = CGFloat(-0.1)
                if run.kick < 1 { let k = run.kick; run.legR.eulerAngles.x = CGFloat(k < 0.35 ? -1.0 * (k / 0.35) : -1.0 + 2.9 * ((k - 0.35) / 0.65) * (1 - (k - 0.35) / 1.3)); run.kneeR.eulerAngles.x = CGFloat(k < 0.35 ? 1.2 * (k / 0.35) : 1.2 * (1 - (k - 0.35) / 0.65)); run.armL.eulerAngles.x = CGFloat(0.8) }
                if let c = celebrate, c == run.home { run.armL.eulerAngles.x = CGFloat.pi * 0.95; run.armR.eulerAngles.x = CGFloat.pi * 0.95; run.elbL.eulerAngles.x = 0; run.elbR.eulerAngles.x = 0; run.node.position.y = CGFloat(abs(sin(t * 7 + Double(id % 5))) * 0.22) }
            }
            if run.mode == 2 { let g = max(0, sin(t * 0.7 + Double(id))); if g > 0.35 { run.armR.eulerAngles.x = CGFloat(-1.5 - g * 0.8); run.elbR.eulerAngles.x = -0.6 } }
            if run.mode == 3 {                      // assistant referee: flag low, raised for offside
                let up = t < (flagUntil[id] ?? 0)
                run.armR.eulerAngles.x = CGFloat(up ? -2.7 : -0.5); run.elbR.eulerAngles.x = CGFloat(up ? -0.1 : -1.3)
                if let fh = run.flagHand, let fl = run.flagNode { fl.position = fh.worldPosition }
            }
            if let av = run.avatar {
                let tL = -Float(run.legL.eulerAngles.x), tR = -Float(run.legR.eulerAngles.x)
                let aL = -Float(run.armL.eulerAngles.x), aR = -Float(run.armR.eulerAngles.x)
                av.apply(thighL: tL, shinL: tL - Float(run.kneeL.eulerAngles.x), thighR: tR, shinR: tR - Float(run.kneeR.eulerAngles.x),
                         armL: aL, foreL: aL - Float(run.elbL.eulerAngles.x), armR: aR, foreR: aR - Float(run.elbR.eulerAngles.x))
            }
            runners[id] = run
        }
        kickReq = false
        if let cr = runners[carrierId], !shotUp {
            let h = Double(cr.node.eulerAngles.y)
            let bob = CGFloat(abs(sin(cr.phase * 2)) * 0.12)
            ballTarget = SCNVector3(cr.node.position.x + CGFloat(sin(h)) * 0.7, 0.22 + bob, cr.node.position.z + CGFloat(cos(h)) * 0.7)
        }
        // crowd reaction
        let jump = celebrate != nil ? abs(sin(t * 6)) * 0.012 : sin(t * 1.3) * 0.0012
        _ = jump
        let celeb = celebrate != nil
        for (m, r, rows, c, cols, si) in crowdStrips {
            let phase = Double(si) * 1.7 + Double(r) * 0.35 + Double(c) * 0.55
            let wave = max(0, sin(t * 0.9 - Double(c) * 0.45 - Double(si) * 2.0))              // a wave rolls round the stands
            let bob = celeb ? abs(sin(t * 6.5 + phase * 0.3)) * 0.02 : sin(t * 2.3 + phase) * 0.0016 + wave * wave * 0.004
            let tf = SCNMatrix4Mult(SCNMatrix4MakeScale(1 / CGFloat(cols), 1 / CGFloat(rows), 1), SCNMatrix4MakeTranslation(CGFloat(c) / CGFloat(cols), CGFloat(r) / CGFloat(rows) + CGFloat(bob), 0))
            m.diffuse.contentsTransform = tf; m.emission.contentsTransform = tf
        }
        let bp = ballNode.position
        let bx = ballTarget.x - bp.x, bz = ballTarget.z - bp.z
        let bd = sqrt(bx * bx + bz * bz)
        if bd > 0.01 {
            let step = min(bd, CGFloat(shotUp ? 30 : 16) * CGFloat(dt) + bd * 0.12)
            ballNode.position = SCNVector3(bp.x + bx / bd * step, ballTarget.y, bp.z + bz / bd * step)
            ballSpin.eulerAngles.x += bz / bd * step / 0.22; ballSpin.eulerAngles.z -= bx / bd * step / 0.22
        }
        guard camMode != .free else { return }
        camX += (ballNode.position.x * 0.9 - camX) * CGFloat(min(1, dt * 2.4))
        let bpx = ballNode.position.x, bpz = ballNode.position.z
        if t < goalCamUntil, let sc = runners[scorerId] {
            let sp = sc.node.position
            let sign: CGFloat = sp.x >= 0 ? 1 : -1
            camNode.position = SCNVector3(sp.x - sign * 7, 2.2, sp.z + 8.5); aim(SCNVector3(sp.x, 1.4, sp.z))
            camNode.camera?.focusDistance = 10
            return
        }
        switch camMode {
        case .broadcast:
            camNode.position = SCNVector3(camX, 15, 38 + bpz * 0.1); aim(SCNVector3(camX * 0.98 + (bpx - camX) * 0.4, 0, bpz * 0.45 - 4))
        case .endZone:
            let sign: CGFloat = ballHome ? -1 : 1
            camNode.position = SCNVector3(bpx + sign * 30, 7.5, bpz * 0.4); aim(SCNVector3(bpx - sign * 18, 1, bpz * 0.3))
        case .touchline:
            camNode.position = SCNVector3(camX * 0.6, 4.2, 30); aim(SCNVector3(camX * 0.6, 1.4, -34))
        case .tactical:
            camNode.position = SCNVector3(camX * 0.4, 82, 0.1); aim(SCNVector3(camX * 0.4, 0, 0))
        case .free: break
        }
        let cp = camNode.position
        camNode.camera?.focusDistance = camMode == .tactical ? 200 : CGFloat(sqrt((cp.x - bpx) * (cp.x - bpx) + cp.y * cp.y + (cp.z - bpz) * (cp.z - bpz)))
    }
}

/// Optional real characters + motion-capture clips. Drop files into ~/Library/Application Support/FootballManager/Models/:
///   player.dae|usdz|scn          skinned character (e.g. a Mixamo character exported "with skin", FBX→DAE)
///   idle / walk / jog / run / kick / celebrate / dive .dae   animation clips (Mixamo "without skin")
enum CharacterAssets {
    static var dir: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FootballManager/Models", isDirectory: true) }
    static func findURL(_ base: String) -> URL? {
        for e in ["usdz", "dae", "scn", "obj"] { let u = dir.appendingPathComponent("\(base).\(e)"); if FileManager.default.fileExists(atPath: u.path) { return u } }
        return nil
    }
    static let available: Bool = findURL("player") != nil
    static var cache: [String: SCNAnimation] = [:]
    static func clip(_ name: String) -> SCNAnimation? {
        if let c = cache[name] { return c }
        guard let u = findURL(name), let sc = try? SCNScene(url: u, options: nil) else { return nil }
        var found: SCNAnimation?
        sc.rootNode.enumerateHierarchy { n, stop in
            if found == nil, let k = n.animationKeys.first, let pl = n.animationPlayer(forKey: k) { found = pl.animation; stop.pointee = true }
        }
        guard let f = found else { return nil }
        f.repeatCount = ["kick", "dive"].contains(name) ? 1 : (name == "celebrate" ? 3 : .infinity)
        f.blendInDuration = 0.2; f.blendOutDuration = 0.2; f.isRemovedOnCompletion = false
        cache[name] = f; return f
    }
    static func clips() -> [(String, SCNAnimation)] { ["idle", "walk", "jog", "run", "kick", "celebrate", "dive"].compactMap { n in clip(n).map { (n, $0) } } }
    static func make(kitA: NSColor, kitB: NSColor, skin: NSColor, hair: NSColor, height: CGFloat) -> (node: SCNNode, holder: SCNNode)? {
        guard let u = findURL("player"), let sc = try? SCNScene(url: u, options: nil) else { return nil }
        let holder = SCNNode()
        for c in sc.rootNode.childNodes { holder.addChildNode(c) }
        let (mn, mx) = holder.boundingBox; let h = mx.y - mn.y
        guard h > 0.001 else { return nil }
        let k = 1.8 * height / h
        holder.scale = SCNVector3(k, k, k); holder.position.y = -mn.y * k
        holder.enumerateHierarchy { n, _ in
            for m in n.geometry?.materials ?? [] {
                let nm = (m.name ?? "").lowercased()
                let c: NSColor
                if nm.contains("hair") || nm.contains("brow") || nm.contains("lash") { c = hair }
                else if nm.contains("skin") || nm.contains("body") || nm.contains("face") || nm.contains("head") || nm.contains("hand") || nm.contains("eye") { c = skin }
                else if nm.contains("pant") || nm.contains("bottom") || nm.contains("short") || nm.contains("leg") { c = kitB }
                else if nm.contains("shoe") || nm.contains("boot") { c = NSColor(calibratedWhite: 0.08, alpha: 1) }
                else { c = kitA }
                m.lightingModel = .physicallyBased; m.diffuse.contents = c; m.roughness.contents = 0.7
            }
        }
        let wrap = SCNNode(); wrap.addChildNode(holder)
        return (wrap, holder)
    }
}

struct MatchPitch3D: NSViewRepresentable {
    @ObservedObject var match: LiveMatch
    var camMode: CamMode = .broadcast
    func makeCoordinator() -> Stage3D { Stage3D() }
    static let L = 105.0, W = 68.0

    func makeNSView(context: Context) -> SCNView {
        let st = context.coordinator
        let v = SCNView(); let scene = SCNScene(); st.scene = scene
        v.scene = scene; v.delegate = st; v.isPlaying = true; v.rendersContinuously = true; v.preferredFramesPerSecond = 60
        v.antialiasingMode = .multisampling4X; v.backgroundColor = NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.06, alpha: 1)
        scene.background.contents = Self.skyTexture()
        if let hdr = PhotoMaterials.hdriURL { scene.lightingEnvironment.contents = hdr; scene.lightingEnvironment.intensity = 1.1 } else { scene.lightingEnvironment.contents = Self.envTexture(); scene.lightingEnvironment.intensity = 1.3 }
        scene.fogColor = NSColor(calibratedRed: 0.03, green: 0.05, blue: 0.1, alpha: 1); scene.fogStartDistance = 120; scene.fogEndDistance = 360
        Self.buildPitch(scene); Self.buildStadium(scene, match: match); st.crowdStrips = match.crowdStrips
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional; sun.light?.intensity = 1700; sun.light?.color = NSColor(calibratedRed: 1, green: 0.97, blue: 0.9, alpha: 1)
        sun.light?.castsShadow = true; sun.light?.shadowMode = .deferred; sun.light?.shadowRadius = 5; sun.light?.shadowSampleCount = 16; sun.light?.shadowMapSize = CGSize(width: 4096, height: 4096); sun.light?.shadowColor = NSColor(white: 0, alpha: 0.6)
        sun.light?.orthographicScale = 62; sun.light?.zFar = 220; sun.eulerAngles = SCNVector3(-1.05, 0.55, 0); sun.position = SCNVector3(0, 70, 0); scene.rootNode.addChildNode(sun)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 260; amb.light?.color = NSColor(calibratedRed: 0.5, green: 0.6, blue: 0.85, alpha: 1); scene.rootNode.addChildNode(amb)
        for (cx, cz) in [(-66.0, -50.0), (66.0, -50.0), (-66.0, 50.0), (66.0, 50.0)] {
            let sp = SCNNode(); sp.light = SCNLight(); sp.light?.type = .spot; sp.light?.intensity = 1100; sp.light?.spotInnerAngle = 35; sp.light?.spotOuterAngle = 100; sp.light?.temperature = 6800
            sp.position = SCNVector3(cx, 42, cz); sp.look(at: SCNVector3(0, 0, 0)); scene.rootNode.addChildNode(sp)
        }
        let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera?.zFar = 600; cam.camera?.zNear = 0.4; cam.camera?.fieldOfView = 30
        let c = cam.camera!
        c.wantsHDR = true; c.bloomIntensity = 0.55; c.bloomThreshold = 0.8; c.bloomBlurRadius = 10
        c.screenSpaceAmbientOcclusionIntensity = 0.8; c.screenSpaceAmbientOcclusionRadius = 1.0; c.screenSpaceAmbientOcclusionBias = 0.02
        c.vignettingIntensity = 0.5; c.vignettingPower = 1.3; c.contrast = 0.18; c.saturation = 1.18; c.whitePoint = 1.15; c.exposureOffset = -0.15
        c.wantsDepthOfField = true; c.fStop = 3.2; c.focalLength = 60; c.focusDistance = 40; c.focalBlurSampleCount = 14; c.apertureBladeCount = 7
        c.motionBlurIntensity = 0.25; c.grainIntensity = 0.06; c.grainScale = 1.5; c.colorFringeIntensity = 0.5; c.colorFringeStrength = 0.4
        cam.position = SCNVector3(0, 16, 36); cam.look(at: SCNVector3(0, 0, 0), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1)); scene.rootNode.addChildNode(cam); st.camNode = cam; v.pointOfView = cam
        let ball = st.ballNode; let spin = st.ballSpin
        let sph = SCNSphere(radius: 0.22); sph.segmentCount = 48; sph.firstMaterial = Self.mat(NSColor.white, rough: 0.35); sph.firstMaterial?.diffuse.contents = Self.ballTexture(); sph.firstMaterial?.clearCoat.contents = 0.6
        spin.geometry = sph; ball.addChildNode(spin); ball.position = SCNVector3(0, 0.22, 0); scene.rootNode.addChildNode(ball)
        let shadow = SCNNode(geometry: SCNPlane(width: 0.7, height: 0.7)); shadow.geometry?.firstMaterial = { let m = SCNMaterial(); m.diffuse.contents = Self.blobShadow(); m.lightingModel = .constant; m.transparencyMode = .aOne; m.writesToDepthBuffer = false; return m }()
        shadow.eulerAngles.x = -.pi / 2; shadow.position = SCNVector3(0, -0.19, 0); ball.addChildNode(shadow)
        return v
    }

    func updateNSView(_ v: SCNView, context: Context) {
        let st = context.coordinator
        let e = match.engine; let _ = match.tick
        guard let scene = v.scene else { return }
        st.camMode = camMode; v.allowsCameraControl = camMode == .free; st.ballHome = e.ballHome
        let lay = PitchLayout.compute(e, time: Date().timeIntervalSinceReferenceDate)
        let ids = Set(lay.players.map { $0.id })
        let w = match.store.w
        let benchIds = Set((e.home.bench.prefix(7) + e.away.bench.prefix(7)).map { $0.id })
        for (id, r) in st.runners where id > 0 && !ids.contains(id) && !benchIds.contains(id) { r.node.removeFromParentNode(); st.runners[id] = nil; st.targets[id] = nil }
        for p in lay.players {
            let target = SCNVector3((p.pt.x - 0.5) * Self.L, 0, (p.pt.y - 0.5) * Self.W)
            if var ex = st.runners[p.id], ex.mode != 0 { ex.mode = 0; ex.posed = false; ex.node.position.y = 0; st.runners[p.id] = ex }      // substitute runs on
            if st.runners[p.id] == nil, let real = w.players[p.id] {
                let club = w.club(p.home ? e.home.clubId : e.away.clubId)
                var r = Self.makeRunner(real, club: club, home: p.home, gk: p.gk)
                r.mIdle = Double(p.id % 7) * 0.37; r.mWalk = Double(p.id % 9) * 0.11; r.mRun = Double(p.id % 5) * 0.13
                r.node.position = target; scene.rootNode.addChildNode(r.node); st.runners[p.id] = r
            }
            st.targets[p.id] = target
        }
        // ---- officials, managers and benches
        let hc = w.club(e.home.clubId), ac = w.club(e.away.clubId)
        func ensure(_ id: Int, mode: Int, at: SCNVector3, make: () -> Stage3D.Runner?) {
            if st.runners[id] == nil, var r = make() { r.mode = mode; r.node.position = at; r.phase = Double(abs(id) % 11); scene.rootNode.addChildNode(r.node); st.runners[id] = r; st.targets[id] = at }
        }
        let zN = Self.W / 2 + 1.7, zTech = -(Self.W / 2 + 2.7)
        ensure(-1, mode: 0, at: SCNVector3(0, 0, 8)) { Self.makeOfficial(.referee, id: -1, club: nil) }
        ensure(-2, mode: 3, at: SCNVector3(20, 0, zN)) { Self.makeOfficial(.assistant, id: -2, club: nil) }
        if let fl = st.runners[-2]?.flagNode, fl.parent == nil { scene.rootNode.addChildNode(fl) }
        ensure(-3, mode: 3, at: SCNVector3(-20, 0, -zN)) { Self.makeOfficial(.assistant, id: -3, club: nil) }
        if let fl = st.runners[-3]?.flagNode, fl.parent == nil { scene.rootNode.addChildNode(fl) }
        ensure(-4, mode: 2, at: SCNVector3(-12.5, 0, zTech)) { Self.makeOfficial(.manager, id: -4, club: hc) }
        ensure(-5, mode: 2, at: SCNVector3(12.5, 0, zTech)) { Self.makeOfficial(.manager, id: -5, club: ac) }
        st.staffBase[-4] = SCNVector3(-12.5, 0, zTech); st.staffBase[-5] = SCNVector3(12.5, 0, zTech)
        let bx = (lay.ball.x - 0.5) * Self.L, bz = (lay.ball.y - 0.5) * Self.W
        st.targets[-1] = SCNVector3(bx - 5, 0, max(-26, min(26, bz + 9)))
        let awayXs = lay.players.filter { !$0.home }.map { ($0.pt.x - 0.5) * Self.L }.sorted(by: >)
        let homeXs = lay.players.filter { $0.home }.map { ($0.pt.x - 0.5) * Self.L }.sorted()
        st.targets[-2] = SCNVector3(max(0, awayXs.count > 1 ? awayXs[1] : 0), 0, zN)       // offside line, right half
        st.targets[-3] = SCNVector3(min(0, homeXs.count > 1 ? homeXs[1] : 0), 0, -zN)      // offside line, left half
        if let ev = e.events.last, ev.type == .offside, "\(ev.id)" != st.lastOffsideKey { st.lastOffsideKey = "\(ev.id)"; st.flagUntil[bx > 0 ? -2 : -3] = st.last + 2.4 }
        for (club, team, side) in [(hc, e.home, -1.0), (ac, e.away, 1.0)] {
            for (i, bp) in team.bench.prefix(7).enumerated() where !ids.contains(bp.id) {
                let warm = i >= 5
                let at = warm ? SCNVector3(CGFloat(side) * (20 + CGFloat(i - 5) * 3), 0, -(Self.W / 2 + 2.2)) : SCNVector3(CGFloat(side) * 12.5 - 4.4 + CGFloat(i) * 1.5, -0.46, -(Self.W / 2 + 6.0))
                if st.runners[bp.id] == nil, let real = w.players[bp.id] {
                    var r = Self.makeRunner(real, club: club, home: team.clubId == e.home.clubId, gk: bp.natural == .GK)
                    r.mode = warm ? 4 : 1; r.node.position = at; scene.rootNode.addChildNode(r.node); st.runners[bp.id] = r; st.targets[bp.id] = at
                }
                if warm { st.staffBase[bp.id] = at }
            }
        }
        let goal = e.flash == .goal || e.flash == .penaltyGoal
        let shot = e.flash == .goal || e.flash == .penaltyGoal || e.flash == .save || e.flash == .shotOff
        if let c = lay.players.filter({ $0.home == e.ballHome && !$0.gk }).min(by: { hypot($0.pt.x - lay.ball.x, $0.pt.y - lay.ball.y) < hypot($1.pt.x - lay.ball.x, $1.pt.y - lay.ball.y) }) { if shot && st.carrierId == c.id { st.kickReq = true }; st.carrierId = c.id }
        st.shotUp = shot
        st.ballTarget = SCNVector3((lay.ball.x - 0.5) * Self.L, goal ? 1.1 : (shot ? 0.9 : 0.22), (lay.ball.y - 0.5) * Self.W)
        st.celebrate = goal ? e.ballHome : nil
        if goal, let ev = e.events.last(where: { $0.type == .goal || $0.type == .penaltyGoal }) {
            let key = "\(ev.id)"
            if key != st.lastGoalKey {
                st.lastGoalKey = key; st.scorerId = ev.playerId; st.goalCamUntil = st.last + 3.6
                let club = w.club(ev.home ? e.home.clubId : e.away.clubId)
                st.confetti(at: st.runners[ev.playerId]?.node.position ?? SCNVector3(0, 0, 0), colors: [Self.ns(club.colorA), Self.ns(club.colorB), .white])
            }
        }
    }

    // MARK: builders
    enum OfficialKind { case referee, assistant, manager }
    static func makeOfficial(_ kind: OfficialKind, id: Int, club: Club?) -> Stage3D.Runner? {
        guard let kit = AvatarKit.shared else { return nil }
        let h = abs(id &* 40503 &+ 17)
        let skinIdx = [0, 1, 1, 2, 2, 3, 4][h % 7], beard = [0, 0, 1, 2][h % 4]
        let kA: NSColor, kB: NSColor, sock: NSColor?, skinG: NSColor?
        switch kind {
        case .referee: kA = NSColor(calibratedRed: 0.97, green: 0.85, blue: 0.1, alpha: 1); kB = NSColor(calibratedWhite: 0.08, alpha: 1); sock = kB; skinG = nil
        case .assistant: kA = NSColor(calibratedRed: 0.98, green: 0.5, blue: 0.1, alpha: 1); kB = NSColor(calibratedWhite: 0.08, alpha: 1); sock = kB; skinG = nil
        case .manager: let c = NSColor(calibratedWhite: 0.13, alpha: 1); kA = c; kB = c; sock = c; skinG = c
        }
        let inst = kit.instantiate(kitA: kA, kitB: kB, skin: skinIdx, hair: ns(AvatarPalette.hair[h % 6]), beard: beard, bald: h % 9 == 0, boot: NSColor(calibratedWhite: 0.05, alpha: 1),
                                   height: CGFloat(0.97 + Double(h % 9) * 0.01), shirtTex: nil, skinColor: ns(AvatarPalette.skin[skinIdx]), number: 0, surname: "", numColor: .white,
                                   hairStyle: [1, 2, 1, 7, 2, 1][h % 6], bodyW: CGFloat(0.98 + Double(h % 7) * 0.02), headScale: SIMD3<Float>(0.98, 1.0, 1.0), sockColor: sock, skinGarment: skinG)
        let root = SCNNode(); let body = SCNNode(); body.addChildNode(inst.wrap); root.addChildNode(body)
        var r = Stage3D.Runner(node: root, body: body, legL: SCNNode(), legR: SCNNode(), kneeL: SCNNode(), kneeR: SCNNode(), armL: SCNNode(), armR: SCNNode(), elbL: SCNNode(), elbR: SCNNode(), home: true, phase: 0, gk: false)
        r.avatar = inst
        if kind == .assistant, let hi = AvatarKit.shared?.index["RightHand"] {
            let flag = SCNNode()
            let pole = SCNCylinder(radius: 0.012, height: 0.7); pole.firstMaterial = mat(NSColor.black); let pn = SCNNode(geometry: pole); pn.position = SCNVector3(0, 0.3, 0); flag.addChildNode(pn)
            let cloth = SCNPlane(width: 0.5, height: 0.4); let cm = mat(NSColor(calibratedRed: 1, green: 0.85, blue: 0.1, alpha: 1)); cm.isDoubleSided = true; cloth.firstMaterial = cm
            let cn = SCNNode(geometry: cloth); cn.position = SCNVector3(0.25, 0.5, 0); flag.addChildNode(cn)
            cn.runAction(.repeatForever(.sequence([.rotateBy(x: 0, y: 0.5, z: 0, duration: 0.5), .rotateBy(x: 0, y: -0.5, z: 0, duration: 0.5)])))
            r.flagNode = flag; r.flagHand = inst.nodes[hi]
        }
        return r
    }

    static func lum(_ c: NSColor) -> CGFloat { (c.usingColorSpace(.deviceRGB) ?? c.usingColorSpace(.genericRGB) ?? c).brightnessComponent }
    static func mat(_ c: Any, rough: CGFloat = 0.7, metal: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.diffuse.contents = c; m.roughness.contents = rough; m.metalness.contents = metal; return m
    }
    static func ns(_ hex: Int) -> NSColor { NSColor(calibratedRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }

    static func makeRunner(_ p: Player, club: Club, home: Bool, gk: Bool) -> Stage3D.Runner {
        if CharacterAssets.available {
            let skinC = ns(AvatarPalette.skin[clamp(p.look.skin, 0, 5)]), hairC = ns(AvatarPalette.hair[clamp(p.look.hairColor, 0, 5)])
            let kA = gk ? NSColor(calibratedRed: 0.97, green: 0.78, blue: 0.08, alpha: 1) : ns(club.colorA), kB = gk ? NSColor(calibratedWhite: 0.1, alpha: 1) : ns(club.colorB)
            if let ch = CharacterAssets.make(kitA: kA, kitB: kB, skin: skinC, hair: hairC, height: CGFloat(0.97 + Double(p.id % 11) * 0.007)) {
                let root = SCNNode(); let body = SCNNode(); body.addChildNode(ch.node); root.addChildNode(body)
                for (name, anim) in CharacterAssets.clips() { let pl = SCNAnimationPlayer(animation: anim); ch.holder.addAnimationPlayer(pl, forKey: name); pl.stop() }
                ch.holder.animationPlayer(forKey: "idle")?.play()
                var r = Stage3D.Runner(node: root, body: body, legL: SCNNode(), legR: SCNNode(), kneeL: SCNNode(), kneeR: SCNNode(), armL: SCNNode(), armR: SCNNode(), elbL: SCNNode(), elbR: SCNNode(), home: home, phase: 0, gk: gk)
                r.model = true; r.charRoot = ch.holder; r.clip = "idle"; return r
            }
        }
        if let kit = AvatarKit.shared {
            let hairC0 = ns(AvatarPalette.hair[clamp(p.look.hairColor, 0, 5)])
            let kA = gk ? NSColor(calibratedRed: 0.97, green: 0.78, blue: 0.08, alpha: 1) : ns(club.colorA), kB = gk ? NSColor(calibratedWhite: 0.1, alpha: 1) : ns(club.colorB)
            let shortsC = gk ? NSColor(calibratedWhite: 0.12, alpha: 1) : (lum(kB) > 0.85 || lum(kA) < 0.3 ? kB : (kA.blended(withFraction: 0.35, of: .black) ?? kA))
            let bootsC: [NSColor] = [NSColor(calibratedWhite: 0.06, alpha: 1), .white, NSColor(calibratedRed: 1, green: 0.45, blue: 0.05, alpha: 1), NSColor(calibratedRed: 0.1, green: 0.8, blue: 0.9, alpha: 1)]
            let widthF = CGFloat(0.9 + Double(p.attrs[.strength]) / 99.0 * 0.16 + Double((p.id * 13) % 9) / 100.0)
            let wide = [Position.RW, .LW, .RM, .LM].contains(p.position)
            let heightF = CGFloat((gk ? 1.045 : (p.position == .CB ? 1.02 : (wide ? 0.975 : 1.0))) * (0.955 + Double(p.id % 12) * 0.009))
            let inst = kit.instantiate(kitA: kA, kitB: shortsC, skin: p.look.skin, hair: hairC0, beard: p.look.beard, bald: p.look.hairStyle == 0, boot: bootsC[p.id % bootsC.count], height: heightF,
                                       shirtTex: shirtTexture(a: kA, b: kB, style: club.crestStyle, gk: gk), skinColor: ns(AvatarPalette.skin[clamp(p.look.skin, 0, 5)]), number: p.shirt, surname: p.last, numColor: lum(kB) < 0.35 ? .white : kB,
                                       hairStyle: p.look.hairStyle, bodyW: widthF, headScale: SIMD3<Float>(0.93 + Float(p.id % 7) * 0.025, 0.95 + Float(p.id % 5) * 0.025, 0.95 + Float((p.id / 3) % 6) * 0.02))
            let root = SCNNode(); let body = SCNNode(); body.addChildNode(inst.wrap); root.addChildNode(body)
            var r = Stage3D.Runner(node: root, body: body, legL: SCNNode(), legR: SCNNode(), kneeL: SCNNode(), kneeR: SCNNode(), armL: SCNNode(), armR: SCNNode(), elbL: SCNNode(), elbR: SCNNode(), home: home, phase: Double(p.id % 13), gk: gk)
            r.avatar = inst; return r
        }
        let skin = ns(AvatarPalette.skin[clamp(p.look.skin, 0, 5)])
        let hairC = ns(AvatarPalette.hair[clamp(p.look.hairColor, 0, 5)])
        let kitA = gk ? NSColor(calibratedRed: 0.97, green: 0.78, blue: 0.08, alpha: 1) : ns(club.colorA)
        let kitB = gk ? NSColor(calibratedWhite: 0.1, alpha: 1) : ns(club.colorB)
        let shorts = gk ? NSColor(calibratedWhite: 0.12, alpha: 1) : (lum(kitB) > 0.85 || lum(kitA) < 0.3 ? kitB : (kitA.blended(withFraction: 0.35, of: .black) ?? kitA))
        let bootColors: [NSColor] = [NSColor(calibratedWhite: 0.06, alpha: 1), .white, NSColor(calibratedRed: 1, green: 0.45, blue: 0.05, alpha: 1), NSColor(calibratedRed: 0.1, green: 0.8, blue: 0.9, alpha: 1), NSColor(calibratedRed: 0.95, green: 0.1, blue: 0.4, alpha: 1)]
        let boot = bootColors[p.id % bootColors.count]
        let height = CGFloat(0.97 + Double(p.id % 11) * 0.007)       // slight height variation
        let build = CGFloat(0.95 + Double((p.id / 3) % 7) * 0.02)
        let root = SCNNode(); let body = SCNNode(); body.scale = SCNVector3(build, height, build); root.addChildNode(body)
        func cap(_ r: CGFloat, _ h: CGFloat, _ m: SCNMaterial) -> SCNNode { let g = SCNCapsule(capRadius: r, height: h); g.radialSegmentCount = 28; g.capSegmentCount = 12; g.firstMaterial = m; return SCNNode(geometry: g) }
        let kitMat = mat(shirtTexture(a: kitA, b: kitB, style: club.crestStyle, gk: gk), rough: 0.78); kitMat.specular.contents = NSColor(white: 0.25, alpha: 1)
        let skinMat = mat(skin, rough: 0.55); skinMat.specular.contents = NSColor(white: 0.35, alpha: 1)
        // torso
        let torso = cap(0.17, 0.62, kitMat); torso.position = SCNVector3(0, 1.3, 0); torso.scale = SCNVector3(1.12, 1, 0.64); body.addChildNode(torso)
        for sx: CGFloat in [-1, 1] { let sh = SCNSphere(radius: 0.075); sh.firstMaterial = kitMat; let sn = SCNNode(geometry: sh); sn.position = SCNVector3(sx * 0.2, 1.5, 0); body.addChildNode(sn) }
        let collar = SCNTorus(ringRadius: 0.075, pipeRadius: 0.014); collar.firstMaterial = mat(kitB, rough: 0.8); let cn = SCNNode(geometry: collar); cn.position = SCNVector3(0, 1.585, 0); body.addChildNode(cn)
        let num = SCNPlane(width: 0.3, height: 0.3); num.firstMaterial = mat(numberImage(p.shirt, color: lum(kitB) < 0.35 ? .white : kitB), rough: 1); num.firstMaterial?.transparencyMode = .aOne
        let numNode = SCNNode(geometry: num); numNode.position = SCNVector3(0, 1.3, -0.108); numNode.eulerAngles.y = .pi; body.addChildNode(numNode)
        let nm = SCNPlane(width: 0.34, height: 0.07); nm.firstMaterial = mat(nameImage(p.last.uppercased(), color: lum(kitB) < 0.35 ? .white : kitB), rough: 1); nm.firstMaterial?.transparencyMode = .aOne
        let nmNode = SCNNode(geometry: nm); nmNode.position = SCNVector3(0, 1.5, -0.104); nmNode.eulerAngles.y = .pi; body.addChildNode(nmNode)
        // shorts
        let pelvis = cap(0.175, 0.28, mat(shorts, rough: 0.8)); pelvis.position = SCNVector3(0, 0.97, 0); pelvis.scale = SCNVector3(1.12, 1, 0.7); body.addChildNode(pelvis)
        func leg(_ x: CGFloat) -> (SCNNode, SCNNode) {
            let hip = SCNNode(); hip.position = SCNVector3(x, 0.92, 0)
            let thigh = cap(0.092, 0.5, skinMat); thigh.position = SCNVector3(0, -0.22, 0); hip.addChildNode(thigh)
            let short = cap(0.104, 0.28, mat(shorts, rough: 0.8)); short.position = SCNVector3(0, -0.1, 0); hip.addChildNode(short)
            let knee = SCNNode(); knee.position = SCNVector3(0, -0.44, 0); hip.addChildNode(knee)
            let sock = cap(0.066, 0.46, mat(kitA, rough: 0.85)); sock.position = SCNVector3(0, -0.21, 0); knee.addChildNode(sock)
            let band = SCNTorus(ringRadius: 0.067, pipeRadius: 0.012); band.firstMaterial = mat(kitB, rough: 0.8); let bn = SCNNode(geometry: band); bn.position = SCNVector3(0, -0.08, 0); knee.addChildNode(bn)
            let b = SCNBox(width: 0.105, height: 0.075, length: 0.29, chamferRadius: 0.035); b.firstMaterial = mat(boot, rough: 0.35, metal: 0.1)
            let bnode = SCNNode(geometry: b); bnode.position = SCNVector3(0, -0.45, 0.065); knee.addChildNode(bnode)
            body.addChildNode(hip); return (hip, knee)
        }
        let (lL, kL) = leg(-0.095), (lR, kR) = leg(0.095)
        func arm(_ x: CGFloat) -> (SCNNode, SCNNode) {
            let sh = SCNNode(); sh.position = SCNVector3(x, 1.5, 0)
            let up = cap(0.055, 0.34, kitMat); up.position = SCNVector3(0, -0.15, 0); sh.addChildNode(up)
            let elbow = SCNNode(); elbow.position = SCNVector3(0, -0.3, 0); sh.addChildNode(elbow)
            let fore = cap(0.044, 0.32, skinMat); fore.position = SCNVector3(0, -0.14, 0); elbow.addChildNode(fore)
            let hand = SCNSphere(radius: 0.05); hand.firstMaterial = gk ? mat(NSColor(calibratedRed: 0.95, green: 0.4, blue: 0.1, alpha: 1), rough: 0.6) : skinMat
            let hn = SCNNode(geometry: hand); hn.position = SCNVector3(0, -0.31, 0); elbow.addChildNode(hn)
            body.addChildNode(sh); return (sh, elbow)
        }
        let (aL, eL) = arm(-0.245), (aR, eR) = arm(0.245)
        // head, face
        let neck = cap(0.048, 0.1, skinMat); neck.position = SCNVector3(0, 1.62, 0); body.addChildNode(neck)
        let head = SCNSphere(radius: 0.112); head.segmentCount = 40; head.firstMaterial = skinMat
        let hn = SCNNode(geometry: head); hn.position = SCNVector3(0, 1.76, 0); hn.scale = SCNVector3(0.9, 1.1, 1.0); body.addChildNode(hn)
        for sx: CGFloat in [-1, 1] { let ear = SCNSphere(radius: 0.026); ear.firstMaterial = skinMat; let en = SCNNode(geometry: ear); en.position = SCNVector3(sx * 0.1, 1.76, -0.005); en.scale = SCNVector3(0.5, 1, 0.8); body.addChildNode(en) }
        let face = SCNNode(); face.position = SCNVector3(0, 1.77, 0.098); body.addChildNode(face)
        for sx: CGFloat in [-1, 1] {
            let white = SCNSphere(radius: 0.017); white.firstMaterial = mat(NSColor.white, rough: 0.3); let wn = SCNNode(geometry: white); wn.position = SCNVector3(sx * 0.04, 0.02, 0.0); wn.scale = SCNVector3(1, 0.7, 0.5); face.addChildNode(wn)
            let iris = SCNSphere(radius: 0.009); iris.firstMaterial = mat(p.look.hairColor > 2 ? NSColor(calibratedRed: 0.2, green: 0.45, blue: 0.7, alpha: 1) : NSColor(calibratedRed: 0.18, green: 0.1, blue: 0.05, alpha: 1), rough: 0.2); let inode = SCNNode(geometry: iris); inode.position = SCNVector3(sx * 0.04, 0.02, 0.008); face.addChildNode(inode)
            let brow = cap(0.006, 0.04, mat(hairC, rough: 0.9)); brow.eulerAngles.z = .pi / 2 + sx * 0.12; brow.position = SCNVector3(sx * 0.04, 0.052, 0.003); face.addChildNode(brow)
        }
        let nose = SCNSphere(radius: 0.015); nose.firstMaterial = mat(skin.blended(withFraction: 0.12, of: .brown) ?? skin, rough: 0.6); let nn = SCNNode(geometry: nose); nn.position = SCNVector3(0, -0.012, 0.018); nn.scale = SCNVector3(0.8, 1.1, 1); face.addChildNode(nn)
        let mouth = cap(0.005, 0.04, mat(NSColor(calibratedRed: 0.45, green: 0.18, blue: 0.18, alpha: 1), rough: 0.5)); mouth.eulerAngles.z = .pi / 2; mouth.position = SCNVector3(0, -0.058, 0.006); face.addChildNode(mouth)
        let st = p.look.hairStyle
        if st != 0 {
            let big = st == 4 ? 1.5 : (st == 3 ? 1.25 : 1.0)
            let hair = SCNSphere(radius: 0.118 * big); hair.segmentCount = 36; hair.firstMaterial = mat(hairC, rough: 0.85)
            let hnode = SCNNode(geometry: hair); hnode.position = SCNVector3(0, 1.8 + (st == 4 ? 0.02 : 0), -0.018); hnode.scale = SCNVector3(0.98, st == 2 ? 0.66 : (st == 5 ? 0.98 : 0.78), 1.04); body.addChildNode(hnode)
            if st == 5 { let tail = cap(0.05, 0.3, mat(hairC)); tail.position = SCNVector3(0, 1.68, -0.12); body.addChildNode(tail) }
            if st == 6 { let bun = SCNSphere(radius: 0.05); bun.firstMaterial = mat(hairC); let bn = SCNNode(geometry: bun); bn.position = SCNVector3(0, 1.92, -0.045); body.addChildNode(bn) }
            if st == 7 { let fr = SCNSphere(radius: 0.06); fr.firstMaterial = mat(hairC, rough: 0.8); let fnn = SCNNode(geometry: fr); fnn.position = SCNVector3(0.02, 1.85, 0.05); fnn.scale = SCNVector3(1.2, 0.5, 0.8); body.addChildNode(fnn) }
        }
        if p.look.beard > 0 { let b = SCNSphere(radius: 0.082); b.firstMaterial = mat(hairC.withAlphaComponent(p.look.beard == 1 ? 0.5 : 1), rough: 0.95); let bn = SCNNode(geometry: b); bn.position = SCNVector3(0, 1.715, 0.04); bn.scale = SCNVector3(1.0, 0.75, 0.85); body.addChildNode(bn) }
        return Stage3D.Runner(node: root, body: body, legL: lL, legR: lR, kneeL: kL, kneeR: kR, armL: aL, armR: aR, elbL: eL, elbR: eR, home: home, phase: Double(p.id % 13), gk: gk)
    }

    static func buildPitch(_ scene: SCNScene) {
        let g = SCNPlane(width: 400, height: 300); g.firstMaterial = mat(NSColor(calibratedRed: 0.05, green: 0.12, blue: 0.06, alpha: 1), rough: 1)
        let gn = SCNNode(geometry: g); gn.eulerAngles.x = -.pi / 2; gn.position.y = -0.03; scene.rootNode.addChildNode(gn)
        let pitch = SCNPlane(width: L + 10, height: W + 10)
        let m = mat(pitchTexture(), rough: 0.88); m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 16
        let real = PhotoMaterials.load()
        m.multiply.contents = real?.detail ?? grassDetail(); m.multiply.wrapS = .repeat; m.multiply.wrapT = .repeat; m.multiply.contentsTransform = SCNMatrix4MakeScale(34, 22, 1); m.multiply.mipFilter = .linear; m.multiply.maxAnisotropy = 16
        m.normal.contents = real?.normal ?? grassDetail(); m.normal.wrapS = .repeat; m.normal.wrapT = .repeat; m.normal.contentsTransform = SCNMatrix4MakeScale(34, 22, 1); m.normal.intensity = real == nil ? 0.7 : 1.4
        if let r = real?.rough { m.roughness.contents = r; m.roughness.wrapS = .repeat; m.roughness.wrapT = .repeat; m.roughness.contentsTransform = SCNMatrix4MakeScale(34, 22, 1) }
        pitch.firstMaterial = m
        let pn = SCNNode(geometry: pitch); pn.eulerAngles.x = -.pi / 2; scene.rootNode.addChildNode(pn)
        for sx in [-1.0, 1.0] {
            let frame = SCNNode(); frame.position = SCNVector3(sx * L / 2, 0, 0)
            let white = mat(NSColor.white, rough: 0.25, metal: 0.3)
            for z in [-3.66, 3.66] { let post = SCNCylinder(radius: 0.06, height: 2.44); post.radialSegmentCount = 20; post.firstMaterial = white; let n = SCNNode(geometry: post); n.position = SCNVector3(0, 1.22, z); frame.addChildNode(n) }
            let bar = SCNCylinder(radius: 0.06, height: 7.32); bar.radialSegmentCount = 20; bar.firstMaterial = white; let bn = SCNNode(geometry: bar); bn.eulerAngles.x = .pi / 2; bn.position = SCNVector3(0, 2.44, 0); frame.addChildNode(bn)
            let netM = SCNMaterial(); netM.diffuse.contents = netTexture(); netM.isDoubleSided = true; netM.transparencyMode = .aOne; netM.lightingModel = .constant
            netM.diffuse.wrapS = .repeat; netM.diffuse.wrapT = .repeat; netM.diffuse.contentsTransform = SCNMatrix4MakeScale(14, 5, 1)
            let back = SCNPlane(width: 7.32, height: 2.44); back.firstMaterial = netM; let bkn = SCNNode(geometry: back); bkn.eulerAngles.y = .pi / 2; bkn.position = SCNVector3(sx * 2.0, 1.22, 0); frame.addChildNode(bkn)
            for z in [-3.66, 3.66] { let side = SCNPlane(width: 2.0, height: 2.44); side.firstMaterial = netM; let sn = SCNNode(geometry: side); sn.position = SCNVector3(sx * 1.0, 1.22, z); frame.addChildNode(sn) }
            let top = SCNPlane(width: 2.0, height: 7.32); top.firstMaterial = netM; let tn = SCNNode(geometry: top); tn.eulerAngles.x = -.pi / 2; tn.position = SCNVector3(sx * 1.0, 2.44, 0); frame.addChildNode(tn)
            scene.rootNode.addChildNode(frame)
        }
        for (x, z) in [(-52.5, -34.0), (52.5, -34.0), (-52.5, 34.0), (52.5, 34.0)] {
            let pole = SCNCylinder(radius: 0.022, height: 1.7); pole.firstMaterial = mat(NSColor.white, rough: 0.3); let pn2 = SCNNode(geometry: pole); pn2.position = SCNVector3(x, 0.85, z); scene.rootNode.addChildNode(pn2)
            let flag = SCNPlane(width: 0.55, height: 0.4); let fm = mat(NSColor(calibratedRed: 1, green: 0.86, blue: 0.1, alpha: 1), rough: 0.7); fm.emission.contents = NSColor(calibratedRed: 1, green: 0.8, blue: 0.1, alpha: 1); fm.emission.intensity = 0.35; fm.isDoubleSided = true; flag.firstMaterial = fm
            let holder = SCNNode(); holder.position = SCNVector3(x, 1.5, z)
            let fn = SCNNode(geometry: flag); fn.position = SCNVector3(0.27, 0, 0); holder.addChildNode(fn)
            holder.runAction(.repeatForever(.sequence([.rotateBy(x: 0, y: 0.45, z: 0, duration: 0.9), .rotateBy(x: 0, y: -0.45, z: 0, duration: 0.9)])))
            scene.rootNode.addChildNode(holder)
        }
    }

    /// Team bench: seats, glass shelter, roof and club-coloured sign, on the far touchline behind the advertising boards.
    static func buildDugout(_ scene: SCNScene, centerX: CGFloat, club: Club) {
        let z = -(W / 2 + 6.0)
        let dark = mat(NSColor(calibratedWhite: 0.12, alpha: 1), rough: 0.5, metal: 0.4)
        let seat = SCNBox(width: 11, height: 0.12, length: 0.6, chamferRadius: 0.02); seat.firstMaterial = mat(ns(club.colorA), rough: 0.6)
        let sn = SCNNode(geometry: seat); sn.position = SCNVector3(centerX, 0.47, z - 0.15); scene.rootNode.addChildNode(sn)
        for k in 0..<6 { let leg = SCNBox(width: 0.08, height: 0.47, length: 0.08, chamferRadius: 0); leg.firstMaterial = dark; let ln = SCNNode(geometry: leg); ln.position = SCNVector3(centerX - 5 + CGFloat(k) * 2, 0.235, z - 0.15); scene.rootNode.addChildNode(ln) }
        let back = SCNBox(width: 11, height: 0.8, length: 0.08, chamferRadius: 0.02); back.firstMaterial = mat(ns(club.colorA), rough: 0.6)
        let bn = SCNNode(geometry: back); bn.position = SCNVector3(centerX, 0.92, z - 0.55); scene.rootNode.addChildNode(bn)
        let glass = SCNMaterial(); glass.diffuse.contents = NSColor(calibratedRed: 0.6, green: 0.8, blue: 0.9, alpha: 0.18); glass.lightingModel = .physicallyBased; glass.roughness.contents = 0.05; glass.transparency = 0.35; glass.isDoubleSided = true
        let wall = SCNBox(width: 11.6, height: 1.6, length: 0.05, chamferRadius: 0); wall.firstMaterial = glass
        let wn = SCNNode(geometry: wall); wn.position = SCNVector3(centerX, 1.6, z - 0.75); scene.rootNode.addChildNode(wn)
        for sx: CGFloat in [-1, 1] { let sideP = SCNBox(width: 0.05, height: 1.6, length: 1.7, chamferRadius: 0); sideP.firstMaterial = glass; let n = SCNNode(geometry: sideP); n.position = SCNVector3(centerX + sx * 5.8, 1.6, z - 0.0); scene.rootNode.addChildNode(n) }
        let roof = SCNBox(width: 12, height: 0.1, length: 2.3, chamferRadius: 0.02); roof.firstMaterial = dark
        let rn = SCNNode(geometry: roof); rn.position = SCNVector3(centerX, 2.5, z - 0.1); rn.eulerAngles.x = 0.06; scene.rootNode.addChildNode(rn)
        let sign = SCNBox(width: 6, height: 0.35, length: 0.06, chamferRadius: 0); let sm = SCNMaterial(); let st = adTexture(club.name.uppercased(), a: ns(club.colorA), b: ns(club.colorB)); sm.diffuse.contents = st; sm.emission.contents = st; sm.emission.intensity = 0.8; sm.lightingModel = .constant; sign.firstMaterial = sm
        let sg = SCNNode(geometry: sign); sg.position = SCNVector3(centerX, 2.3, z + 1.05); scene.rootNode.addChildNode(sg)
    }

    static func roundedRingPath(outerHX: CGFloat, outerHZ: CGFloat, innerHX: CGFloat, innerHZ: CGFloat, r: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        p.appendRoundedRect(NSRect(x: -outerHX, y: -outerHZ, width: outerHX * 2, height: outerHZ * 2), xRadius: r, yRadius: r)
        p.appendRoundedRect(NSRect(x: -innerHX, y: -innerHZ, width: innerHX * 2, height: innerHZ * 2), xRadius: max(2, r - 6), yRadius: max(2, r - 6))
        p.windingRule = .evenOdd; p.flatness = 0.1
        return p
    }

    static func buildStadium(_ scene: SCNScene, match: LiveMatch) {
        let club = match.store.w.club(match.engine.home.clubId)
        let away = match.store.w.club(match.engine.away.clubId)
        let concrete = mat(NSColor(calibratedWhite: 0.3, alpha: 1), rough: 0.9)
        var strips: [(SCNMaterial, Int, Int, Int, Int, Int)] = []
        func stand(_ width: CGFloat, base: CGFloat, angle: CGFloat, tex: NSImage, index: Int, flagColors: [NSColor]) {
            let alpha: CGFloat = 0.72, hS: CGFloat = 30
            let rows = 8, cols = 10
            let holder = SCNNode(); holder.eulerAngles.y = angle
            let cw = width / CGFloat(cols), rh = hS / CGFloat(rows)
            for r in 0..<rows { for c in 0..<cols {
                let m = mat(tex, rough: 1); m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 8; m.diffuse.wrapT = .repeat; m.diffuse.wrapS = .repeat
                m.emission.contents = tex; m.emission.intensity = 0.42; m.emission.wrapS = .repeat; m.emission.wrapT = .repeat; m.isDoubleSided = true
                let tf = SCNMatrix4Mult(SCNMatrix4MakeScale(1 / CGFloat(cols), 1 / CGFloat(rows), 1), SCNMatrix4MakeTranslation(CGFloat(c) / CGFloat(cols), CGFloat(r) / CGFloat(rows), 0))
                m.diffuse.contentsTransform = tf; m.emission.contentsTransform = tf
                strips.append((m, r, rows, c, cols, index))
                let pl = SCNPlane(width: cw + 0.02, height: rh + 0.02); pl.firstMaterial = m
                let n = SCNNode(geometry: pl)
                let u = -width / 2 + cw * (CGFloat(c) + 0.5), v = rh * (CGFloat(r) + 0.5)
                n.position = SCNVector3(u, 1.0 + v * cos(alpha), -(base + v * sin(alpha))); n.eulerAngles.x = -alpha
                holder.addChildNode(n)
            } }
            let run = hS * sin(alpha), rise = hS * cos(alpha)
            let wall = SCNBox(width: width + 4, height: 1.0 + rise, length: 1.2, chamferRadius: 0); wall.firstMaterial = concrete
            let wn = SCNNode(geometry: wall); wn.position = SCNVector3(0, (1.0 + rise) / 2, -(base + run + 0.6)); holder.addChildNode(wn)
            // fans waving flags
            var g = SystemRandomNumberGenerator()
            for _ in 0..<24 {
                let u = CGFloat.random(in: (-width / 2 + 3)...(width / 2 - 3), using: &g), v = CGFloat.random(in: 3...(hS - 5), using: &g)
                let fn = SCNNode(); fn.position = SCNVector3(u, 1.0 + v * cos(alpha), -(base + v * sin(alpha)) + 0.5)
                let pole = SCNCylinder(radius: 0.025, height: 2.0); pole.firstMaterial = mat(NSColor(calibratedWhite: 0.15, alpha: 1)); let pn = SCNNode(geometry: pole); pn.position = SCNVector3(0, 1.0, 0); fn.addChildNode(pn)
                let cloth = SCNPlane(width: 1.5, height: 1.0); let cm = mat(flagColors.randomElement() ?? .white, rough: 0.9); cm.isDoubleSided = true; cm.emission.contents = cm.diffuse.contents; cm.emission.intensity = 0.25; cloth.firstMaterial = cm
                let cn = SCNNode(geometry: cloth); cn.position = SCNVector3(0.75, 1.5, 0); fn.addChildNode(cn)
                let d = Double.random(in: 0.5...1.1, using: &g)
                cn.runAction(.repeatForever(.sequence([.rotateBy(x: 0, y: 0.7, z: 0.1, duration: d), .rotateBy(x: 0, y: -0.7, z: -0.1, duration: d)])))
                fn.runAction(.repeatForever(.sequence([.rotateBy(x: 0, y: 0, z: 0.35, duration: d * 1.6), .rotateBy(x: 0, y: 0, z: -0.35, duration: d * 1.6)])))
                holder.addChildNode(fn)
            }
            scene.rootNode.addChildNode(holder)
        }
        let home = crowdTexture(a: ns(club.colorA), b: ns(club.colorB), seed: 1), away2 = crowdTexture(a: ns(away.colorA), b: ns(away.colorB), seed: 2)
        let homeFlags = [ns(club.colorA), ns(club.colorB), .white], awayFlags = [ns(away.colorA), ns(away.colorB), .white]
        stand(L + 36, base: W / 2 + 8, angle: 0, tex: home, index: 0, flagColors: homeFlags)          // far side
        stand(L + 36, base: W / 2 + 8, angle: .pi, tex: home, index: 1, flagColors: homeFlags)        // near side
        stand(W + 30, base: L / 2 + 9, angle: .pi / 2, tex: away2, index: 2, flagColors: awayFlags)   // end A (away fans)
        stand(W + 30, base: L / 2 + 9, angle: -.pi / 2, tex: home, index: 3, flagColors: homeFlags)   // end B
        buildDugout(scene, centerX: -12.5, club: club); buildDugout(scene, centerX: 12.5, club: away)
        // corner infill so the bowl is closed
        for (cx, cz, ang) in [(-1.0, -1.0, 0.8), (1.0, -1.0, -0.8), (-1.0, 1.0, 2.35), (1.0, 1.0, -2.35)] {
            let holder = SCNNode(); holder.position = SCNVector3(CGFloat(cx) * (L / 2 + 20), 0, CGFloat(cz) * (W / 2 + 18)); holder.eulerAngles.y = CGFloat(ang)
            let alpha: CGFloat = 0.72, hS: CGFloat = 30
            let cm = mat(home, rough: 1); cm.emission.contents = home; cm.emission.intensity = 0.42; cm.isDoubleSided = true
            let pl = SCNPlane(width: 44, height: hS); pl.firstMaterial = cm; let n = SCNNode(geometry: pl); n.eulerAngles.x = -alpha
            n.position = SCNVector3(0, 1.0 + hS / 2 * cos(alpha), -(hS / 2 * sin(alpha))); holder.addChildNode(n); scene.rootNode.addChildNode(holder)
        }
        match.crowdStrips = strips
        // camera flashes in the stands
        for (cx, cz, w, ang) in [(0.0, -(W / 2 + 22), L + 20, 0.0), (0.0, W / 2 + 22, L + 20, Double.pi), (-(L / 2 + 24), 0.0, W + 10, Double.pi / 2), (L / 2 + 24, 0.0, W + 10, -Double.pi / 2)] {
            let ps = SCNParticleSystem(); ps.birthRate = 55; ps.particleLifeSpan = 0.16; ps.particleLifeSpanVariation = 0.1; ps.particleSize = 0.6; ps.particleImage = MatchPitch3D.haloTexture(); ps.particleColor = NSColor(calibratedWhite: 1, alpha: 1)
            ps.emitterShape = SCNPlane(width: CGFloat(w), height: 22); ps.blendMode = .additive; ps.particleVelocity = 0; ps.isLightingEnabled = false
            let n = SCNNode(); n.position = SCNVector3(cx, 11, cz); n.eulerAngles.y = CGFloat(ang); n.addParticleSystem(ps); scene.rootNode.addChildNode(n)
        }
        // smoke flares lit behind each goal
        for sx in [-1.0, 1.0] {
            let fl = SCNParticleSystem(); fl.birthRate = 14; fl.particleLifeSpan = 4; fl.particleSize = 1.4; fl.particleSizeVariation = 0.6; fl.particleColor = NSColor(calibratedRed: 0.9, green: 0.15, blue: 0.1, alpha: 0.35)
            fl.particleVelocity = 2.5; fl.acceleration = SCNVector3(0, 0.6, 0); fl.spreadingAngle = 25; fl.emittingDirection = SCNVector3(0, 1, 0); fl.blendMode = .alpha; fl.isLightingEnabled = false
            let n = SCNNode(); n.position = SCNVector3(CGFloat(sx) * (L / 2 + 18), 4, 9); n.addParticleSystem(fl); scene.rootNode.addChildNode(n)
        }
        // LED ribbon + advertising boards
        let ad = adTexture(club.name.uppercased(), a: ns(club.colorA), b: ns(club.colorB))
        let adM = SCNMaterial(); adM.diffuse.contents = ad; adM.emission.contents = ad; adM.emission.intensity = 1.1; adM.lightingModel = .constant; adM.diffuse.wrapS = .repeat
        for sz in [-1.0, 1.0] { let b = SCNBox(width: L + 10, height: 0.95, length: 0.12, chamferRadius: 0.02); b.firstMaterial = adM; let n = SCNNode(geometry: b); n.position = SCNVector3(0, 0.48, CGFloat(sz) * (W / 2 + 4.6)); n.eulerAngles.y = sz > 0 ? .pi : 0; scene.rootNode.addChildNode(n) }
        for sx in [-1.0, 1.0] { let b = SCNBox(width: W + 9, height: 0.95, length: 0.12, chamferRadius: 0.02); b.firstMaterial = adM; let n = SCNNode(geometry: b); n.position = SCNVector3(CGFloat(sx) * (L / 2 + 5.6), 0.48, 0); n.eulerAngles.y = sx > 0 ? -.pi / 2 : .pi / 2; scene.rootNode.addChildNode(n) }
        // floodlights with halos and light shafts
        let halo = SCNPlane(width: 14, height: 14); let hm = SCNMaterial(); hm.diffuse.contents = haloTexture(); hm.lightingModel = .constant; hm.blendMode = .add; hm.writesToDepthBuffer = false; halo.firstMaterial = hm
        for (x, z) in [(-66.0, -50.0), (66.0, -50.0), (-66.0, 50.0), (66.0, 50.0)] {
            let pole = SCNCylinder(radius: 0.55, height: 44); pole.firstMaterial = concrete; let pn = SCNNode(geometry: pole); pn.position = SCNVector3(x, 22, z); scene.rootNode.addChildNode(pn)
            let panel = SCNBox(width: 8, height: 4.5, length: 0.5, chamferRadius: 0); let pm = SCNMaterial(); pm.diffuse.contents = NSColor.white; pm.emission.contents = NSColor.white; pm.emission.intensity = 4; pm.lightingModel = .constant; panel.firstMaterial = pm
            let pnl = SCNNode(geometry: panel); pnl.position = SCNVector3(x, 44, z); pnl.look(at: SCNVector3(0, 0, 0)); scene.rootNode.addChildNode(pnl)
            let hn = SCNNode(geometry: halo); hn.position = SCNVector3(x, 44, z); hn.constraints = [SCNBillboardConstraint()]; scene.rootNode.addChildNode(hn)
            let cone = SCNCone(topRadius: 0.4, bottomRadius: 16, height: 62); let cmat = SCNMaterial(); cmat.diffuse.contents = coneTexture(); cmat.lightingModel = .constant; cmat.blendMode = .add; cmat.writesToDepthBuffer = false; cmat.isDoubleSided = true; cone.firstMaterial = cmat
            let cnode = SCNNode(geometry: cone); cnode.position = SCNVector3(x * 0.5, 22, z * 0.5); cnode.look(at: SCNVector3(x, 44, z)); cnode.eulerAngles.x += .pi / 2; cnode.opacity = 0.16
            scene.rootNode.addChildNode(cnode)
        }
    }

    // MARK: textures

    static func shirtTexture(a: NSColor, b: NSColor, style: Int, gk: Bool) -> NSImage {
        let s = CGSize(width: 256, height: 256)
        return NSImage(size: s, flipped: false) { _ in
            a.setFill(); NSRect(origin: .zero, size: s).fill()
            b.setFill()
            if !gk {
                switch style {
                case 1: for i in stride(from: 0, to: 256, by: 51) { NSRect(x: CGFloat(i), y: 0, width: 25, height: 256).fill() }
                case 2: NSRect(x: 0, y: 96, width: 256, height: 56).fill()
                case 3: for i in stride(from: 0, to: 256, by: 64) { NSRect(x: 0, y: CGFloat(i), width: 256, height: 28).fill() }
                case 4: NSRect(x: 128, y: 0, width: 128, height: 256).fill()
                default: NSRect(x: 0, y: 214, width: 256, height: 42).fill()
                }
            }
            NSGradient(colors: [NSColor.black.withAlphaComponent(0.0), NSColor.black.withAlphaComponent(0.16)])?.draw(in: NSRect(origin: .zero, size: s), angle: 270)      // soft fabric shading, hem darker
            NSGradient(colors: [NSColor.white.withAlphaComponent(0.04), NSColor.clear, NSColor.black.withAlphaComponent(0.05)])?.draw(in: NSRect(origin: .zero, size: s), angle: 0)
            return true
        }
    }
    static func nameImage(_ n: String, color: NSColor) -> NSImage {
        let s = CGSize(width: 256, height: 56)
        return NSImage(size: s, flipped: false) { _ in
            NSColor.clear.setFill(); NSRect(origin: .zero, size: s).fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 40, weight: .heavy), .foregroundColor: color, .kern: 2.0]
            let str = NSAttributedString(string: String(n.prefix(12)), attributes: attrs); let sz = str.size()
            str.draw(at: NSPoint(x: (s.width - sz.width) / 2, y: (s.height - sz.height) / 2)); return true
        }
    }
    static func grassDetail() -> NSImage {
        let s = CGSize(width: 256, height: 256)
        return NSImage(size: s, flipped: false) { _ in
            NSColor(calibratedWhite: 0.78, alpha: 1).setFill(); NSRect(origin: .zero, size: s).fill()
            var g = SystemRandomNumberGenerator()
            for _ in 0..<9000 {
                let w = CGFloat.random(in: 0.8...1.8, using: &g), h = CGFloat.random(in: 4...11, using: &g)
                NSColor(calibratedWhite: CGFloat.random(in: 0.45...1.0, using: &g), alpha: 0.55).setFill()
                NSRect(x: CGFloat.random(in: 0...256, using: &g), y: CGFloat.random(in: 0...256, using: &g), width: w, height: h).fill()
            }
            return true
        }
    }
    static func envTexture() -> NSImage {
        NSImage(size: CGSize(width: 512, height: 256), flipped: false) { r in
            NSGradient(colors: [NSColor(calibratedRed: 0.12, green: 0.16, blue: 0.24, alpha: 1), NSColor(calibratedRed: 0.5, green: 0.55, blue: 0.62, alpha: 1), NSColor(calibratedRed: 0.1, green: 0.14, blue: 0.09, alpha: 1)], atLocations: [0, 0.5, 1], colorSpace: .deviceRGB)?.draw(in: r, angle: 90); return true
        }
    }
    static func blobShadow() -> NSImage {
        NSImage(size: CGSize(width: 64, height: 64), flipped: false) { r in
            NSGradient(colors: [NSColor.black.withAlphaComponent(0.55), NSColor.black.withAlphaComponent(0)])?.draw(fromCenter: NSPoint(x: 32, y: 32), radius: 0, toCenter: NSPoint(x: 32, y: 32), radius: 32, options: []); return true
        }
    }
    static func haloTexture() -> NSImage {
        NSImage(size: CGSize(width: 128, height: 128), flipped: false) { _ in
            NSGradient(colors: [NSColor.white.withAlphaComponent(0.95), NSColor(calibratedRed: 0.8, green: 0.9, blue: 1, alpha: 0.25), NSColor.black.withAlphaComponent(0)], atLocations: [0, 0.25, 1], colorSpace: .deviceRGB)?.draw(fromCenter: NSPoint(x: 64, y: 64), radius: 0, toCenter: NSPoint(x: 64, y: 64), radius: 64, options: []); return true
        }
    }
    static func coneTexture() -> NSImage {
        NSImage(size: CGSize(width: 8, height: 128), flipped: false) { r in
            NSGradient(colors: [NSColor.white, NSColor(calibratedWhite: 0.35, alpha: 1), NSColor.black])?.draw(in: r, angle: 90); return true
        }
    }
    static func pitchTexture() -> NSImage {
        let s = CGSize(width: 3072, height: 2000)
        return NSImage(size: s, flipped: false) { r in
            let m: CGFloat = 130, ppm = (s.width - 2 * m) / 105
            let stripes = 20
            for i in 0..<stripes { (i % 2 == 0 ? NSColor(calibratedRed: 0.21, green: 0.55, blue: 0.24, alpha: 1) : NSColor(calibratedRed: 0.14, green: 0.45, blue: 0.2, alpha: 1)).setFill(); NSRect(x: CGFloat(i) * s.width / CGFloat(stripes), y: 0, width: s.width / CGFloat(stripes) + 1, height: s.height).fill() }
            var g = SystemRandomNumberGenerator()
            for _ in 0..<30000 { let a = CGFloat.random(in: 0.015...0.045, using: &g); (Bool.random(using: &g) ? NSColor.white : NSColor.black).withAlphaComponent(a).setFill(); NSBezierPath(ovalIn: NSRect(x: CGFloat.random(in: 0...s.width, using: &g), y: CGFloat.random(in: 0...s.height, using: &g), width: CGFloat.random(in: 3...9, using: &g), height: CGFloat.random(in: 3...9, using: &g))).fill() }
            for _ in 0..<120 { NSColor(calibratedRed: 0.25, green: 0.2, blue: 0.1, alpha: 0.05).setFill(); NSBezierPath(ovalIn: NSRect(x: CGFloat.random(in: 0...s.width, using: &g), y: CGFloat.random(in: 0...s.height, using: &g), width: CGFloat.random(in: 40...140, using: &g), height: CGFloat.random(in: 40...100, using: &g))).fill() }   // worn patches
            NSColor.white.withAlphaComponent(0.93).setStroke()
            let p = NSBezierPath(); p.lineWidth = 0.13 * ppm
            p.append(NSBezierPath(rect: NSRect(x: m, y: m, width: s.width - 2 * m, height: s.height - 2 * m)))
            p.move(to: NSPoint(x: s.width / 2, y: m)); p.line(to: NSPoint(x: s.width / 2, y: s.height - m))
            p.append(NSBezierPath(ovalIn: NSRect(x: s.width / 2 - 9.15 * ppm, y: s.height / 2 - 9.15 * ppm, width: 18.3 * ppm, height: 18.3 * ppm)))
            for left in [true, false] {
                let bw = 16.5 * ppm, bh = 40.3 * ppm, gw = 5.5 * ppm, gh = 18.3 * ppm
                p.append(NSBezierPath(rect: NSRect(x: left ? m : s.width - m - bw, y: s.height / 2 - bh / 2, width: bw, height: bh)))
                p.append(NSBezierPath(rect: NSRect(x: left ? m : s.width - m - gw, y: s.height / 2 - gh / 2, width: gw, height: gh)))
                NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: (left ? m + 11 * ppm : s.width - m - 11 * ppm) - 0.18 * ppm, y: s.height / 2 - 0.18 * ppm, width: 0.36 * ppm, height: 0.36 * ppm)).fill()
                let arc = NSBezierPath(); arc.appendArc(withCenter: NSPoint(x: left ? m + 11 * ppm : s.width - m - 11 * ppm, y: s.height / 2), radius: 9.15 * ppm, startAngle: left ? -53 : 127, endAngle: left ? 53 : 233); arc.lineWidth = 0.13 * ppm; arc.stroke()
            }
            p.stroke()
            for (cx, cy, a0, a1) in [(m, m, 0.0, 90.0), (s.width - m, m, 90.0, 180.0), (s.width - m, s.height - m, 180.0, 270.0), (m, s.height - m, 270.0, 360.0)] {
                let arc = NSBezierPath(); arc.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: 1.0 * ppm, startAngle: CGFloat(a0), endAngle: CGFloat(a1)); arc.lineWidth = 0.13 * ppm; arc.stroke()
            }
            NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: s.width / 2 - 0.2 * ppm, y: s.height / 2 - 0.2 * ppm, width: 0.4 * ppm, height: 0.4 * ppm)).fill()
            return true
        }
    }
    static func crowdTexture(a: NSColor, b: NSColor, seed: Int) -> NSImage {
        let s = CGSize(width: 4096, height: 1024)
        return NSImage(size: s, flipped: false) { _ in
            NSColor(calibratedWhite: 0.05, alpha: 1).setFill(); NSRect(origin: .zero, size: s).fill()
            var g = SystemRandomNumberGenerator()
            let skins: [NSColor] = AvatarPalette.skin.map { NSColor(calibratedRed: CGFloat(($0 >> 16) & 255) / 255, green: CGFloat(($0 >> 8) & 255) / 255, blue: CGFloat($0 & 255) / 255, alpha: 1) }
            let hairs: [NSColor] = AvatarPalette.hair.map { NSColor(calibratedRed: CGFloat(($0 >> 16) & 255) / 255, green: CGFloat(($0 >> 8) & 255) / 255, blue: CGFloat($0 & 255) / 255, alpha: 1) }
            let others: [NSColor] = [.white, NSColor(calibratedWhite: 0.25, alpha: 1), NSColor(calibratedRed: 0.1, green: 0.2, blue: 0.5, alpha: 1), NSColor(calibratedWhite: 0.6, alpha: 1), .systemYellow, NSColor(calibratedRed: 0.2, green: 0.5, blue: 0.3, alpha: 1)]
            let rowH: CGFloat = 36
            var y: CGFloat = -10
            while y < s.height {
                let shade = 0.55 + 0.45 * (y / s.height)
                var x: CGFloat = CGFloat.random(in: 0...20, using: &g)
                while x < s.width {
                    let r = Double.random(in: 0...1, using: &g)
                    let shirt: NSColor = r < 0.5 ? a : (r < 0.68 ? b : others.randomElement()!)
                    let skin = skins[min(5, Int(abs(Double.random(in: -1...1, using: &g)) * 2.4) + (seed == 2 ? 0 : 0))]
                    let w: CGFloat = CGFloat.random(in: 20...26, using: &g)
                    // torso
                    shirt.blended(withFraction: 1 - shade, of: .black)?.setFill()
                    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: rowH * 0.62), xRadius: 7, yRadius: 7).fill()
                    // head
                    skin.blended(withFraction: 1 - shade, of: .black)?.setFill()
                    NSBezierPath(ovalIn: NSRect(x: x + w * 0.27, y: y + rowH * 0.58, width: w * 0.46, height: w * 0.5)).fill()
                    // hair
                    hairs.randomElement()!.blended(withFraction: 1 - shade, of: .black)?.setFill()
                    NSBezierPath(ovalIn: NSRect(x: x + w * 0.25, y: y + rowH * 0.58 + w * 0.3, width: w * 0.5, height: w * 0.26)).fill()
                    let roll = Double.random(in: 0...1, using: &g)
                    if roll < 0.09 {                                  // arms in the air
                        skin.blended(withFraction: 1 - shade, of: .black)?.setFill()
                        NSRect(x: x + w * 0.08, y: y + rowH * 0.5, width: 3.2, height: rowH * 0.55).fill(); NSRect(x: x + w * 0.82, y: y + rowH * 0.5, width: 3.2, height: rowH * 0.55).fill()
                    } else if roll < 0.15 {                           // beanie / cap
                        a.blended(withFraction: 1 - shade, of: .black)?.setFill(); NSBezierPath(ovalIn: NSRect(x: x + w * 0.24, y: y + rowH * 0.58 + w * 0.26, width: w * 0.52, height: w * 0.3)).fill()
                    } else if roll < 0.24 {                           // striped shirt
                        b.blended(withFraction: 1 - shade, of: .black)?.setFill(); for k in 0..<3 { NSRect(x: x + 3 + CGFloat(k) * (w / 3.2), y: y + 1, width: 3, height: rowH * 0.55).fill() }
                    }
                    NSColor.black.withAlphaComponent(0.18).setFill(); NSRect(x: x + w * 0.55, y: y, width: w * 0.45, height: rowH * 0.6).fill()      // side shading
                    if Double.random(in: 0...1, using: &g) < 0.07 { a.setFill(); NSRect(x: x + w * 0.1, y: y + rowH * 0.45, width: w * 0.8, height: 5).fill() }     // scarf
                    if Double.random(in: 0...1, using: &g) < 0.012 { NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: x + w * 0.4, y: y + rowH * 0.8, width: 4, height: 4)).fill() }   // phone light
                    x += w + CGFloat.random(in: -1...2, using: &g)
                }
                NSColor(calibratedWhite: 0.02, alpha: 0.6).setFill(); NSRect(x: 0, y: y - 2, width: s.width, height: 3).fill()    // row edge
                y += rowH
            }
            return true
        }
    }
    static func skyTexture() -> NSImage {
        NSImage(size: CGSize(width: 16, height: 256), flipped: false) { r in
            NSGradient(colors: [NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.08, alpha: 1), NSColor(calibratedRed: 0.06, green: 0.1, blue: 0.2, alpha: 1)])?.draw(in: r, angle: 90); return true
        }
    }
    static func ballTexture() -> NSImage {
        let s = CGSize(width: 512, height: 256)
        return NSImage(size: s, flipped: false) { _ in
            NSColor(calibratedWhite: 0.97, alpha: 1).setFill(); NSRect(origin: .zero, size: s).fill(); NSColor(calibratedWhite: 0.08, alpha: 1).setFill()
            for (x, y) in [(80.0, 128.0), (256.0, 60.0), (256.0, 200.0), (420.0, 128.0), (170.0, 200.0), (340.0, 200.0), (170.0, 56.0), (340.0, 56.0)] {
                let p = NSBezierPath(); for k in 0..<5 { let a = CGFloat(k) * 2 * .pi / 5 - .pi / 2; let pt = NSPoint(x: x + cos(a) * 30, y: y + sin(a) * 30); k == 0 ? p.move(to: pt) : p.line(to: pt) }; p.close(); p.fill()
            }
            return true
        }
    }
    static func netTexture() -> NSImage {
        let s = CGSize(width: 64, height: 64)
        return NSImage(size: s, flipped: false) { _ in
            NSColor.clear.setFill(); NSRect(origin: .zero, size: s).fill(); NSColor.white.withAlphaComponent(0.7).setStroke()
            let p = NSBezierPath(); p.lineWidth = 1.4
            p.move(to: NSPoint(x: 0, y: 0)); p.line(to: NSPoint(x: 64, y: 64)); p.move(to: NSPoint(x: 0, y: 64)); p.line(to: NSPoint(x: 64, y: 0))
            p.stroke(); return true
        }
    }
    static func adTexture(_ text: String, a: NSColor, b: NSColor) -> NSImage {
        let s = CGSize(width: 2048, height: 64)
        return NSImage(size: s, flipped: false) { _ in
            a.setFill(); NSRect(origin: .zero, size: s).fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 38, weight: .heavy), .foregroundColor: b]
            var x: CGFloat = 20
            while x < s.width { let str = NSAttributedString(string: text + "   •   ", attributes: attrs); str.draw(at: NSPoint(x: x, y: 12)); x += str.size().width }
            return true
        }
    }
    static func numberImage(_ n: Int, color: NSColor) -> NSImage {
        let s = CGSize(width: 128, height: 128)
        return NSImage(size: s, flipped: false) { _ in
            NSColor.clear.setFill(); NSRect(origin: .zero, size: s).fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 100, weight: .black), .foregroundColor: color]
            let str = NSAttributedString(string: "\(n)", attributes: attrs); let sz = str.size()
            str.draw(at: NSPoint(x: (s.width - sz.width) / 2, y: (s.height - sz.height) / 2)); return true
        }
    }
}

extension MatchVisualPanel {
    @ViewBuilder var eventBanner: some View {
        let e = match.engine
        if let ev = e.events.last(where: { [.yellow, .red, .sub, .injury, .penaltyMiss].contains($0.type) }), e.minute - ev.minute <= 1 {
            let tint: Color = ev.type == .yellow ? .yellow : (ev.type == .red ? Theme.bad : (ev.type == .sub ? Theme.accent : (ev.type == .injury ? Theme.warn : .white)))
            let title = ev.type == .yellow ? "YELLOW CARD" : (ev.type == .red ? "RED CARD" : (ev.type == .sub ? "SUBSTITUTION" : (ev.type == .injury ? "INJURY" : "PENALTY MISSED")))
            VStack { HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(tint).frame(width: ev.type == .yellow || ev.type == .red ? 14 : 5, height: 26)
                VStack(alignment: .leading, spacing: 0) { Text(title).font(.system(size: 10, weight: .heavy)).tracking(2).foregroundStyle(tint); Text(ev.text).font(.system(size: 13, weight: .semibold)).lineLimit(1) }
                Text(ev.label).font(.system(size: 12, weight: .bold).monospacedDigit()).foregroundStyle(.secondary)
            }.padding(.horizontal, 14).padding(.vertical, 8).background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 8)).shadow(radius: 8)
                Spacer() }.padding(.top, 46).allowsHitTesting(false).transition(.move(edge: .top).combined(with: .opacity)).animation(.easeOut(duration: 0.25), value: ev.id)
        }
    }
    @ViewBuilder var goalCard: some View {
        let e = match.engine
        if let ev = e.events.last(where: { $0.type == .goal || $0.type == .penaltyGoal }), e.minute - ev.minute <= 2, !e.finished || e.minute - ev.minute <= 2,
           let p = match.store.w.players[ev.playerId] {
            let club = match.store.w.club(ev.home ? e.home.clubId : e.away.clubId)
            VStack { Spacer()
                HStack(spacing: 12) {
                    AvatarView(player: p, kitA: club.colorA, kitB: club.colorB, size: 64)
                    VStack(alignment: .leading, spacing: 2) { Text("GOAL").font(.system(size: 11, weight: .heavy)).tracking(2).foregroundStyle(Theme.gold); Text(p.name).font(.system(size: 20, weight: .bold)); Text("\(ev.label) • \(club.name)").font(.caption).foregroundStyle(.secondary) }
                    CrestView(club: club, size: 36)
                }.padding(14).background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 10)).shadow(radius: 10).transition(.move(edge: .bottom).combined(with: .opacity))
            }.padding(18).allowsHitTesting(false).animation(.easeOut(duration: 0.3), value: ev.id)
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
            goalCard
            eventBanner
            HStack(spacing: 6) {
                if mode == 1 { Picker("", selection: $cam) { ForEach(CamMode.allCases, id: \.rawValue) { Text($0.label).tag($0) } }.frame(width: 130).labelsHidden() }
                Picker("", selection: $mode) { Text("2D").tag(0); Text("3D").tag(1) }.pickerStyle(.segmented).frame(width: 90)
                Button { expanded.toggle() } label: { Image(systemName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }.help(expanded ? "Shrink" : "Expand")
            }.padding(8)
        }
    }
}


/// Real photographic (CC0, Poly Haven) pitch detail and night HDRI, if downloaded by tools/fetch_assets.py.
enum PhotoMaterials {
    static var dir: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FootballManager/Models", isDirectory: true) }
    static var hdriURL: URL? { let u = dir.appendingPathComponent("stadium.hdr"); return FileManager.default.fileExists(atPath: u.path) ? u : nil }
    static func load() -> (detail: NSImage, normal: NSImage, rough: NSImage?)? {
        guard let d = NSImage(contentsOf: dir.appendingPathComponent("pitch_diffuse.jpg")), let n = NSImage(contentsOf: dir.appendingPathComponent("pitch_normal.jpg")) else { return nil }
        // keep only the photo's luminance detail (our own stripes provide the pitch colour) and lift it so it multiplies as a gentle variation
        let size = d.size
        let gray = NSImage(size: size, flipped: false) { r in
            NSColor(calibratedWhite: 0.78, alpha: 1).setFill(); r.fill()
            d.draw(in: r, from: .zero, operation: .luminosity, fraction: 1)
            NSColor(calibratedWhite: 1, alpha: 0.22).setFill(); r.fill(using: .plusLighter)
            return true
        }
        return (gray, n, NSImage(contentsOf: dir.appendingPathComponent("pitch_rough.jpg")))
    }
}
