import SwiftUI

/// Normalised pitch coordinates: x 0...1 along the length (home attacks toward x = 1), y 0...1 across the width.
struct PitchPoint { var x: Double; var y: Double }

struct VisualPlayer: Identifiable { let id: Int; let name: String; let home: Bool; let gk: Bool; var pt: PitchPoint }

enum PitchLayout {
    static func compute(_ e: MatchEngine, time: Double, progress: Double = 1) -> (players: [VisualPlayer], ball: PitchPoint) {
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
        return stage(e, out, progress: progress)
    }

    /// Stages the minute's key action so the ball and the players involved do exactly what the commentary says.
    static func stage(_ e: MatchEngine, _ base: [VisualPlayer], progress p: Double) -> (players: [VisualPlayer], ball: PitchPoint) {
        var out = base
        func idx(_ id: Int) -> Int? { out.firstIndex { $0.id == id } }
        func pos(_ id: Int) -> PitchPoint? { idx(id).map { out[$0].pt } }
        func place(_ id: Int, _ pt: PitchPoint) { if let i = idx(id) { out[i].pt = PitchPoint(x: clamp(pt.x, 0.01, 0.99), y: clamp(pt.y, 0.03, 0.97)) } }
        func abs(_ homeTeam: Bool, depth: Double, lat: Double) -> PitchPoint { PitchPoint(x: homeTeam ? depth : 1 - depth, y: homeTeam ? lat : 1 - lat) }
        func path(_ pts: [PitchPoint], _ t: Double) -> PitchPoint {
            guard pts.count > 1 else { return pts.first ?? PitchPoint(x: 0.5, y: 0.5) }
            let seg = Double(pts.count - 1), f = min(max(t, 0), 1) * seg
            let i = min(Int(f), pts.count - 2), u = f - Double(i)
            let eased = u * u * (3 - 2 * u)
            return PitchPoint(x: pts[i].x + (pts[i + 1].x - pts[i].x) * eased, y: pts[i].y + (pts[i + 1].y - pts[i].y) * eased)
        }
        let ballX = e.ballHome ? e.ballDepth : 1 - e.ballDepth
        guard let pl = e.play else {
            // open play: the ball is passed between the two attackers nearest to it, then carried
            let near = out.filter { $0.home == e.ballHome && !$0.gk }.sorted { hypot($0.pt.x - ballX, $0.pt.y - e.ballLat) < hypot($1.pt.x - ballX, $1.pt.y - e.ballLat) }
            if near.count >= 2 {
                let a = near[0].pt, b = near[1].pt
                return (out, path([PitchPoint(x: a.x + (e.ballHome ? 0.01 : -0.01), y: a.y), PitchPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), PitchPoint(x: b.x + (e.ballHome ? 0.01 : -0.01), y: b.y)], p))
            }
            return (out, PitchPoint(x: ballX, y: e.ballLat))
        }
        // who attacks in this play
        let attHome: Bool
        switch pl.type {
        case .save: attHome = !pl.home                 // event belongs to the keeper's side
        case .foul, .yellow, .red: attHome = !pl.home  // fouling side defends
        default: attHome = pl.home
        }
        let goalX = attHome ? 1.0 : 0.0
        func atk(_ d: Double, _ lat: Double) -> PitchPoint { abs(attHome, depth: d, lat: lat) }
        let keeperId = out.first { $0.home != attHome && $0.gk }?.id
        switch pl.type {
        case .goal, .penaltyGoal, .save, .shotOff, .blocked, .penaltyMiss, .chance:
            let shooterId = (pl.type == .save) ? pl.other : pl.actor
            let isPen = pl.type == .penaltyGoal || pl.type == .penaltyMiss
            let shooterPos0 = pos(shooterId) ?? PitchPoint(x: attHome ? 0.8 : 0.2, y: 0.5)
            let shootLat = isPen ? 0.5 : (shooterPos0.y + (0.5 - shooterPos0.y) * 0.45)
            let shootAt = isPen ? atk(0.89, 0.5) : atk(0.84, attHome ? shootLat : 1 - shootLat)
            place(shooterId, isPen ? atk(0.86, 0.5) : shootAt)
            var route: [PitchPoint] = []
            if !isPen, pl.creator >= 0, let c = pos(pl.creator) {
                let cAt = PitchPoint(x: attHome ? min(c.x + 0.1, 0.72) : max(c.x - 0.1, 0.28), y: c.y)
                place(pl.creator, cAt)
                route = [PitchPoint(x: attHome ? cAt.x - 0.08 : cAt.x + 0.08, y: cAt.y), cAt, shootAt]
            } else if !isPen {
                route = [PitchPoint(x: attHome ? shootAt.x - 0.14 : shootAt.x + 0.14, y: shootAt.y), shootAt]
            } else { route = [shootAt] }
            let gkPos = abs(!attHome, depth: 0.03, lat: 0.5)
            let target: PitchPoint
            switch pl.type {
            case .goal, .penaltyGoal: target = PitchPoint(x: goalX, y: 0.5 + (shootLat > 0.5 ? 0.03 : -0.03))
            case .save:
                let sv = PitchPoint(x: attHome ? 0.975 : 0.025, y: 0.5 + (shootLat - 0.5) * 0.35)
                if let k = keeperId { place(k, sv) }
                target = sv
            case .blocked:
                target = PitchPoint(x: attHome ? shootAt.x + 0.035 : shootAt.x - 0.035, y: shootAt.y + 0.015)
                if let d = out.first(where: { $0.home != attHome && !$0.gk && hypot($0.pt.x - shootAt.x, $0.pt.y - shootAt.y) < 0.2 })?.id { place(d, target) }
            case .penaltyMiss, .shotOff: target = PitchPoint(x: attHome ? 1.0 : 0.0, y: shootLat > 0.5 ? 0.37 - 0.06 : 0.63 + 0.06)
            default: // chance broken up by a challenge
                target = PitchPoint(x: attHome ? shootAt.x + 0.02 : shootAt.x - 0.02, y: shootAt.y)
            }
            if pl.type == .goal || pl.type == .penaltyGoal { if let k = keeperId { place(k, PitchPoint(x: gkPos.x, y: 0.5 + (shootLat > 0.5 ? -0.05 : 0.05))) } }
            else if pl.type == .penaltyMiss, let k = keeperId { place(k, PitchPoint(x: attHome ? 0.98 : 0.02, y: 0.5)) }
            // more attackers join the box for a shot
            for q in out.indices where out[q].home == attHome && !out[q].gk && out[q].id != shooterId && out[q].id != pl.creator {
                let d = attHome ? out[q].pt.x : 1 - out[q].pt.x
                if d > 0.55 { out[q].pt.x = attHome ? max(out[q].pt.x, 0.8) : min(out[q].pt.x, 0.2) }
            }
            return (out, path(route + [target], p))
        case .corner:
            let flagY = Double(e.minute % 2 == 0 ? 0.03 : 0.97)
            let flag = PitchPoint(x: attHome ? 0.985 : 0.015, y: flagY)
            let boxPlayers = out.indices.filter { out[$0].home == attHome && !out[$0].gk }
            for (n, q) in boxPlayers.enumerated() where n % 2 == 0 { out[q].pt = PitchPoint(x: attHome ? 0.9 + Double(n % 4) * 0.012 : 0.1 - Double(n % 4) * 0.012, y: 0.38 + Double(n) * 0.025) }
            let defenders = out.indices.filter { out[$0].home != attHome && !out[$0].gk }
            for (n, q) in defenders.enumerated() where n % 2 == 0 { out[q].pt = PitchPoint(x: attHome ? 0.93 : 0.07, y: 0.4 + Double(n) * 0.02) }
            if let k = keeperId { place(k, PitchPoint(x: attHome ? 0.985 : 0.015, y: 0.5)) }
            return (out, path([flag, PitchPoint(x: attHome ? 0.92 : 0.08, y: 0.5)], p))
        case .foul, .yellow, .red:
            let f = pos(pl.actor) ?? PitchPoint(x: ballX, y: e.ballLat)
            if pl.other >= 0 { place(pl.other, PitchPoint(x: f.x + (attHome ? 0.012 : -0.012), y: f.y + 0.012)) }
            return (out, PitchPoint(x: f.x + (attHome ? 0.008 : -0.008), y: f.y))
        case .offside:
            let s = pos(pl.actor) ?? PitchPoint(x: ballX, y: e.ballLat)
            let line = atk(0.88, attHome ? s.y : 1 - s.y)
            place(pl.actor, line)
            let from = pos(pl.creator) ?? PitchPoint(x: line.x + (attHome ? -0.25 : 0.25), y: s.y)
            return (out, path([from, PitchPoint(x: line.x + (attHome ? -0.03 : 0.03), y: line.y)], p))
        default:
            return (out, PitchPoint(x: ballX, y: e.ballLat))
        }
    }
}

struct MatchPitch2D: View {
    @ObservedObject var match: LiveMatch
    var body: some View {
        let e = match.engine
        let _ = match.tick
        let dur = max(0.15, min(0.9, match.store.settings.simSpeed * 0.95))
        TimelineView(.animation(minimumInterval: 1.0 / 20)) { tl in
            let now = tl.date.timeIntervalSinceReferenceDate
            let lay = PitchLayout.compute(e, time: now, progress: min(1, max(0, (now - match.tickStamp) / max(0.1, dur * 0.9))))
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
                        .position(x: 12 + lay.ball.x * (w - 24), y: 10 + lay.ball.y * (h - 20))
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
    var body: some View {
        ZStack(alignment: .topTrailing) {
            MatchPitch2D(match: match)
            goalCard
            eventBanner
            Button { expanded.toggle() } label: { Image(systemName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }.help(expanded ? "Shrink" : "Expand").padding(8)
        }
    }
}
