import SwiftUI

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
