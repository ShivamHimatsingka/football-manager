import Foundation

/// A player's snapshot inside a match.
struct MatchPlayer: Identifiable {
    var id: Int
    var name: String
    var slotPos: Position
    var natural: Position
    var attrs: Attributes
    var overall: Int
    var fitModifier: Double
    var energy: Double
    var morale: Double
    var sharpness: Double
    var form: Double
    var instruction: PlayerInstruction
    var personality: Personality
    var injuryProne: Int
    var isHome: Bool
    var depthShift = 0.0          // how much higher (+) or deeper (-) than the role's normal spot the manager placed this slot
    // tracking
    var goals = 0, assists = 0, shots = 0, onTarget = 0, yellow = 0, red = 0, saves = 0, fouls = 0, keyPasses = 0, tackles = 0
    var minutesOn = 0
    var started = true
    var injured = false
    var off = false
    var ratingBonus = 0.0
    var passes = 0, passOK = 0
    var conceded = 0

    var effMult: Double {
        let e = 0.62 + 0.38 * clamp(energy / 100, 0, 1)
        let m = 0.92 + 0.16 * clamp(morale / 100, 0, 1)
        let s = 0.96 + 0.06 * clamp(sharpness / 100, 0, 1)
        let f = 0.97 + 0.06 * clamp((form - 5) / 3, 0, 1)
        return e * m * s * f * fitModifier
    }
    func a(_ x: Attr) -> Double { Double(attrs[x]) * effMult }
}

struct MatchTeam {
    var clubId: Int
    var name: String
    var short: String
    var colorA: Int
    var colorB: Int
    var pitch: [MatchPlayer]
    var bench: [MatchPlayer]
    var tactics: Tactics
    var chemistry: Double
    var managerAbility: Int
    var assistantAbility: Int
    var subsUsed = 0
    var stats = TeamMatchStats()
    var sentOff: [MatchPlayer] = []
    var usedSubs: [MatchPlayer] = []
    var allUsed: [MatchPlayer] { pitch + sentOff + usedSubs }
}

struct TeamStrength {
    var control = 50.0, attack = 50.0, defense = 50.0, keeper = 50.0
}

final class MatchEngine {
    var home: MatchTeam
    var away: MatchTeam
    var rng: SeededRNG
    var minute = 0
    var hg = 0, ag = 0
    var events: [MatchEvent] = []
    var eventId = 1
    var s1 = 2, s2 = 4
    var homeAdv: Double
    var finished = false
    var commentary: Bool
    var homePoss = 0.0, awayPoss = 0.0
    private var hs = TeamStrength(), aS = TeamStrength()
    private var needsRecalc = true
    var fixtureId: Int
    var attendance: Int
    var intensity = 1.0
    var halfTimeReached = false
    var intensityFactor = 1.0
    var ballHome = true          // which team has the ball (for visualisation)
    var ballDepth = 0.5          // 0 = own goal ... 1 = opposition goal, from the possessing team's view
    var ballLat = 0.5
    var flash: MatchEventType?
    /// The one key action of the current minute, so the visual can stage exactly what the commentary says.
    struct Play { var type: MatchEventType; var home: Bool; var actor: Int; var other: Int; var creator: Int }
    var play: Play?
    var playCreator = -1

    var totalMinutes: Int { 90 + s1 + s2 }
    var firstHalfEnd: Int { 45 + s1 }
    var isHalfTime: Bool { minute == firstHalfEnd }

    init(home: MatchTeam, away: MatchTeam, seed: UInt64, fixtureId: Int, attendance: Int, homeAdvantage: Double, commentary: Bool) {
        self.home = home; self.away = away
        rng = SeededRNG(seed: seed)
        self.fixtureId = fixtureId; self.attendance = attendance
        self.homeAdv = homeAdvantage
        self.commentary = commentary
        s1 = rng.int(1...4); s2 = rng.int(3...7)
        emit(.kickoff, true, -1, text: "Kick-off! \(home.name) v \(away.name) at \(Fmt.grouped(attendance)) fans.")
    }

    func label(_ m: Int) -> String {
        if m <= 45 { return "\(m)'" }
        if m <= 45 + s1 { return "45+\(m - 45)'" }
        let played = m - s1
        if played <= 90 { return "\(played)'" }
        return "90+\(played - 90)'"
    }

    static func playPriority(_ t: MatchEventType) -> Int {
        switch t {
        case .goal, .penaltyGoal: return 9
        case .penaltyMiss: return 8
        case .save, .shotOff, .blocked: return 7
        case .red: return 6
        case .yellow: return 5
        case .corner: return 4
        case .offside: return 3
        case .foul: return 2
        case .chance: return 1
        default: return 0
        }
    }
    func recordPlay(_ t: MatchEventType, _ isHome: Bool, _ pid: Int, _ other: Int) {
        let pr = MatchEngine.playPriority(t)
        guard pr > 0, pr > (play.map { MatchEngine.playPriority($0.type) } ?? 0) else { return }
        play = Play(type: t, home: isHome, actor: pid, other: other, creator: playCreator)
    }

    func emit(_ t: MatchEventType, _ isHome: Bool, _ pid: Int, other: Int = -1, text: String) {
        recordPlay(t, isHome, pid, other)
        if !commentary && !(t == .goal || t == .penaltyGoal || t == .yellow || t == .red || t == .sub || t == .injury || t == .penaltyMiss || t == .halftime || t == .fulltime || t == .kickoff) { return }
        events.append(MatchEvent(id: eventId, minute: minute, label: label(max(minute, 1)), type: t, home: isHome, playerId: pid, otherId: other, text: commentary || t.isKey ? text : text))
        eventId += 1
    }

    // MARK: strengths

    func slotWeights(_ p: Position) -> (c: Double, a: Double, d: Double) {
        switch p {
        case .GK: return (0.1, 0.0, 0.1)
        case .CB: return (0.25, 0.05, 1.0)
        case .RB, .LB: return (0.4, 0.3, 0.8)
        case .CDM: return (0.8, 0.12, 0.7)
        case .CM: return (1.0, 0.35, 0.4)
        case .CAM: return (0.85, 0.75, 0.15)
        case .RM, .LM: return (0.6, 0.55, 0.25)
        case .RW, .LW: return (0.4, 0.95, 0.1)
        case .ST: return (0.3, 1.0, 0.05)
        }
    }

    static let refC = 4.35, refA = 4.9, refD = 5.0   // reference weight sums for a 4-3-3

    func strength(of t: MatchTeam, opp: MatchTeam, isHome: Bool) -> TeamStrength {
        var c = 0.0, a = 0.0, d = 0.0
        var gk = 40.0
        var paceSum = 0.0, paceN = 0.0
        for p in t.pitch {
            let w = slotWeights(p.slotPos)
            var ctl = p.a(.passing) * 0.34 + p.a(.vision) * 0.22 + p.a(.dribbling) * 0.16 + p.a(.decisions) * 0.16 + p.a(.composure) * 0.12
            var att = p.a(.shooting) * 0.2 + p.a(.finishing) * 0.26 + p.a(.dribbling) * 0.14 + p.a(.pace) * 0.14 + p.a(.positioning) * 0.12 + p.a(.passing) * 0.08 + p.a(.acceleration) * 0.06
            var def = p.a(.tackling) * 0.24 + p.a(.marking) * 0.24 + p.a(.positioning) * 0.18 + p.a(.strength) * 0.1 + p.a(.heading) * 0.1 + p.a(.decisions) * 0.08 + p.a(.workRate) * 0.06
            // instructions
            let ds = clamp(p.depthShift, -0.45, 0.45)
            att *= 1 + ds * 0.9; def *= 1 - ds * 0.9; ctl *= 1 + ds * 0.1
            switch p.instruction {
            case .getForward: att *= 1.08; def *= 0.92
            case .stayBack: att *= 0.92; def *= 1.08
            case .shootMore, .longShots: att *= 1.04
            case .passMore: ctl *= 1.05
            case .tackleHarder, .markTight: def *= 1.05
            case .runWide: att *= 1.03
            case .cutInside: att *= 1.03; ctl *= 1.02
            case .none: break
            }
            // out of position penalty is already in fitModifier
            if p.slotPos == .GK {
                gk = p.a(.gkReflexes) * 0.34 + p.a(.gkHandling) * 0.26 + p.a(.gkPositioning) * 0.24 + p.a(.composure) * 0.08 + p.a(.decisions) * 0.08
                c += ctl * w.c * 0.5
            } else {
                c += ctl * w.c; a += att * w.a; d += def * w.d
                paceSum += p.a(.pace); paceN += 1
            }
        }
        // missing players (red cards/injuries) reduce sums naturally
        var ctrl = c / MatchEngine.refC, atk = a / MatchEngine.refA, dfn = d / MatchEngine.refD
        let tac = t.tactics, otac = opp.tactics
        let m = Double(tac.mentality.rawValue)
        atk *= 1 + 0.045 * m
        dfn *= 1 - 0.035 * m
        // pressing and line
        let press = Double(tac.pressing - 3) + (tac.highPress ? 1.0 : 0) - (tac.lowBlock ? 1.5 : 0)
        let workAvg = t.pitch.isEmpty ? 50 : t.pitch.reduce(0) { $0 + $1.a(.workRate) + $1.a(.stamina) } / (2 * Double(t.pitch.count))
        ctrl *= 1 + press * 0.012 * (workAvg / 65)
        ctrl *= 1 + Double(tac.defensiveLine - 3) * 0.008
        // passing style vs opponent pressing
        let passQuality = t.pitch.isEmpty ? 50 : t.pitch.reduce(0) { $0 + $1.a(.passing) } / Double(t.pitch.count)
        let oppPress = Double(otac.pressing - 3) + (otac.highPress ? 1 : 0)
        if tac.passing == .short || tac.possessionPlay {
            ctrl *= 1 + 0.01 * (passQuality - 62) / 10 - 0.006 * max(0, oppPress)
        }
        if tac.passing == .direct || tac.directFootball {
            ctrl *= 0.985
            atk *= 1.015 + 0.0
        }
        if tac.possessionPlay { ctrl *= 1.02; atk *= 0.985 }
        if tac.lowBlock { ctrl *= 0.96; dfn *= 1.045; atk *= 0.97 }
        if tac.highPress { dfn *= 0.985 }
        // width helps if wide players are good at crossing / central heading strength
        let wideCross = t.pitch.filter { [.RW, .LW, .RM, .LM, .RB, .LB].contains($0.slotPos) }.reduce(0.0) { $0 + $1.a(.crossing) } / 4.0 / 65.0
        atk *= 1 + Double(tac.width - 3) * 0.008 * (wideCross - 0.6)
        ctrl *= 1 - Double(tac.width - 3) * 0.004
        // counter-attacking vs opponent high line
        if tac.counterAttack { atk *= 1 + 0.02 + Double(otac.defensiveLine - 3) * 0.015 }
        // tactical coherence
        var coherence = 1.0
        if tac.possessionPlay && tac.directFootball { coherence -= 0.025 }
        if tac.lowBlock && tac.highPress { coherence -= 0.03 }
        if tac.defensiveLine >= 4 && tac.pressing <= 2 { coherence -= 0.02 }
        if tac.counterAttack && tac.possessionPlay { coherence -= 0.015 }
        if tac.lowBlock && tac.defensiveLine >= 4 { coherence -= 0.02 }
        if tac.formation == .f352 || tac.formation == .f343 { if tac.width >= 4 { coherence += 0.008 } }
        if (tac.formation == .f532 || tac.formation == .f541) && (tac.lowBlock || tac.counterAttack) { coherence += 0.012 }
        if tac.formation == .f433 && (tac.highPress || tac.possessionPlay) { coherence += 0.01 }
        if tac.formation == .f4231 && tac.passing != .direct { coherence += 0.006 }
        // formation matchup: midfield numbers
        let myMid = Double(t.pitch.filter { $0.slotPos.line == .mid }.count)
        let oppMid = Double(opp.pitch.filter { $0.slotPos.line == .mid }.count)
        ctrl *= 1 + 0.015 * (myMid - oppMid)
        // chemistry & assistant
        let chem = 1 + (t.chemistry - 60) * 0.0008 + Double(t.assistantAbility - 10) * 0.0006
        let mgr = 1 + Double(t.managerAbility - 10) * 0.0012
        let mult = coherence * chem * mgr
        ctrl *= mult; atk *= mult; dfn *= mult
        if isHome { ctrl *= 1 + homeAdv; atk *= 1 + homeAdv * 0.8; dfn *= 1 + homeAdv * 0.5 }
        // opposition pace vs our line: exposing high line
        let oppPace = paceN > 0 ? 0 : 0
        _ = oppPace
        return TeamStrength(control: ctrl, attack: atk, defense: dfn, keeper: gk * (isHome ? 1 + homeAdv * 0.2 : 1))
    }

    func recalc() {
        hs = strength(of: home, opp: away, isHome: true)
        aS = strength(of: away, opp: home, isHome: false)
        needsRecalc = false
    }
    var strengths: (TeamStrength, TeamStrength) { if needsRecalc { recalc() }; return (hs, aS) }
    func invalidate() { needsRecalc = true }

    // MARK: picking players

    func pick(_ team: MatchTeam, weights: (MatchPlayer) -> Double) -> MatchPlayer? {
        let outfield = team.pitch.filter { $0.slotPos != .GK }
        guard !outfield.isEmpty else { return team.pitch.first }
        let ws = outfield.map { max(0.001, weights($0)) }
        return outfield[rng.weighted(ws)]
    }
    func idx(_ team: Bool, _ id: Int) -> Int? {
        (team ? home.pitch : away.pitch).firstIndex { $0.id == id }
    }
    func modify(_ isHome: Bool, _ id: Int, _ f: (inout MatchPlayer) -> Void) {
        if isHome {
            if let i = home.pitch.firstIndex(where: { $0.id == id }) { f(&home.pitch[i]) }
        } else {
            if let i = away.pitch.firstIndex(where: { $0.id == id }) { f(&away.pitch[i]) }
        }
    }
    func keeper(_ isHome: Bool) -> MatchPlayer? { (isHome ? home.pitch : away.pitch).first { $0.slotPos == .GK } }

    // MARK: main loop

    func step() {
        guard !finished else { return }
        minute += 1
        play = nil; playCreator = -1
        if needsRecalc || minute % 8 == 0 { recalc() }
        let hStr = hs, aStr = aS
        // possession
        let share = clamp(0.5 + 1.7 * (hStr.control - aStr.control) / max(hStr.control + aStr.control, 1), 0.28, 0.72)
        let homeBall = rng.chance(share)
        if homeBall { homePoss += 1 } else { awayPoss += 1 }
        let (att, def) = homeBall ? (hStr, aStr) : (aStr, hStr)
        let attTeam = homeBall ? home : away
        let tempo = 1.0 + Double(attTeam.tactics.tempo - 3) * 0.06 + (attTeam.tactics.directFootball ? 0.05 : 0) - (attTeam.tactics.possessionPlay ? 0.04 : 0)
        let ratio = clamp(pow(att.attack / max(def.defense, 20), 1.15), 0.55, 1.7)
        // passes
        let passRate = (homeBall ? 8.5 : 8.5) * (attTeam.tactics.passing == .short ? 1.15 : (attTeam.tactics.passing == .direct ? 0.8 : 1.0))
        let baseAcc = clamp(0.80 + (att.control - def.control * 0.4) * 0.0012 + (attTeam.tactics.passing == .short ? 0.04 : 0) - (attTeam.tactics.passing == .direct ? 0.08 : 0), 0.55, 0.92)
        let np = Int(passRate * rng.range(0.7, 1.3))
        if homeBall { home.stats.passes += np; home.stats.passesCompleted += Int(Double(np) * baseAcc) }
        else { away.stats.passes += np; away.stats.passesCompleted += Int(Double(np) * baseAcc) }
        // attack opportunity
        ballHome = homeBall
        let evBefore = events.count
        let want = 0.42 + 0.22 * (ratio - 1) + (attTeam.tactics.mentality.rawValue > 0 ? 0.05 : 0)
        ballDepth = clamp(ballDepth * 0.55 + want * 0.45 + rng.gauss(0, 0.07), 0.12, 0.8)
        ballLat = clamp(ballLat * 0.5 + 0.25 + rng.double() * 0.5, 0.08, 0.92)
        flash = nil
        if rng.chance(0.40 * tempo * ratio) { attackSequence(homeBall: homeBall, ratio: ratio); ballDepth = 0.9 }
        else if rng.chance(0.075 * ratio) { corner(homeBall: homeBall) }
        if events.count > evBefore, let e = events.last(where: { $0.type == .goal || $0.type == .penaltyGoal || $0.type == .save || $0.type == .shotOff || $0.type == .red || $0.type == .yellow }) { flash = e.type; if e.type == .goal || e.type == .penaltyGoal { ballDepth = 1.0; ballLat = 0.5 } }
        // fouls, offsides, injuries, cards handled per minute
        miscEvents(homeBall: homeBall)
        // energy
        drain()
        // AI substitutions and tactical response happen via autoManage externally; red card forced adjustments inside
        if minute == firstHalfEnd && !halfTimeReached {
            halfTimeReached = true
            emit(.halftime, true, -1, text: "Half-time: \(home.name) \(hg) - \(ag) \(away.name).")
        }
        if minute >= totalMinutes {
            finished = true
            emit(.fulltime, true, -1, text: "Full-time: \(home.name) \(hg) - \(ag) \(away.name).")
            for i in home.pitch.indices { home.pitch[i].minutesOn += 0 }
        }
        for i in home.pitch.indices { home.pitch[i].minutesOn += 1 }
        for i in away.pitch.indices { away.pitch[i].minutesOn += 1 }
    }

    func drain() {
        for isHome in [true, false] {
            let tac = isHome ? home.tactics : away.tactics
            let rate = 0.14 * (1 + Double(tac.pressing - 3) * 0.12 + Double(tac.tempo - 3) * 0.08 + (tac.highPress ? 0.15 : 0) - (tac.lowBlock ? 0.1 : 0)) * intensityFactor
            if isHome {
                for i in home.pitch.indices {
                    let st = Double(home.pitch[i].attrs[.stamina]) / 100
                    let gkF = home.pitch[i].slotPos == .GK ? 0.3 : 1.0
                    home.pitch[i].energy = max(10, home.pitch[i].energy - rate * (1.35 - st) * gkF * 1.45)
                }
            } else {
                for i in away.pitch.indices {
                    let st = Double(away.pitch[i].attrs[.stamina]) / 100
                    let gkF = away.pitch[i].slotPos == .GK ? 0.3 : 1.0
                    away.pitch[i].energy = max(10, away.pitch[i].energy - rate * (1.35 - st) * gkF * 1.45)
                }
            }
        }
    }

    func attackSequence(homeBall: Bool, ratio: Double) {
        let attT = homeBall ? home : away
        let defT = homeBall ? away : home
        let (aStr, dStr) = homeBall ? (hs, aS) : (aS, hs)
        // creator
        let creator = pick(attT) { p in
            let base = p.a(.vision) * 0.4 + p.a(.passing) * 0.4 + p.a(.dribbling) * 0.2
            let w = self.slotWeights(p.slotPos)
            return base * (w.c * 0.5 + w.a * 0.5)
        }
        // shooter
        let shooter = pick(attT) { p in
            let w = self.slotWeights(p.slotPos)
            var s = (p.a(.shooting) * 0.45 + p.a(.finishing) * 0.4 + p.a(.positioning) * 0.15) * pow(w.a, 2.0) * 3
            if p.instruction == .shootMore || p.instruction == .longShots { s *= 1.35 }
            if p.instruction == .stayBack { s *= 0.4 }
            return s + 1
        }
        guard let shooter = shooter else { return }
        let creatorOK = creator != nil && creator!.id != shooter.id
        playCreator = creatorOK ? creator!.id : -1
        // Does the move break down before a shot?
        let breakdown = clamp(0.30 - (ratio - 1) * 0.15, 0.10, 0.5)
        if rng.chance(breakdown) {
            // tackle / interception
            if let d = pick(defT, weights: { $0.a(.tackling) * self.slotWeights($0.slotPos).d }) {
                modify(!homeBall, d.id) { $0.tackles += 1 }
                if homeBall { away.stats.tackles += 1 } else { home.stats.tackles += 1 }
                if commentary && rng.chance(0.25) {
                    emit(.chance, homeBall, shooter.id, text: pickText(.tackle, [d.name, shooter.name, attT.name]))
                }
            }
            return
        }
        // offside possibility
        let hiLine = Double(defT.tactics.defensiveLine) + (defT.tactics.highPress ? 0.5 : 0)
        if rng.chance(0.07 * (hiLine / 3.0) * (aStr.attack / 65)) {
            if homeBall { home.stats.offsides += 1 } else { away.stats.offsides += 1 }
            emit(.offside, homeBall, shooter.id, text: pickText(.offside, [shooter.name, attT.name]))
            return
        }
        // penalty chance via foul in box
        if rng.chance(0.012 * ratio) {
            let fouler = pick(defT, weights: { 100 - $0.a(.tackling) })
            if let f = fouler {
                modify(!homeBall, f.id) { $0.fouls += 1 }
                if homeBall { away.stats.fouls += 1 } else { home.stats.fouls += 1 }
                emit(.foul, !homeBall, f.id, other: shooter.id, text: "\(f.name) brings down \(shooter.name) in the box! Penalty!")
                if rng.chance(0.12) { giveCard(isHome: !homeBall, player: f, forceYellow: true) }
                takePenalty(homeBall: homeBall)
                return
            }
        }
        // shot quality
        let r = rng.double()
        var xg = r < 0.12 ? rng.range(0.28, 0.5) : (r < 0.42 ? rng.range(0.10, 0.2) : rng.range(0.02, 0.08))
        xg *= clamp(pow(aStr.attack / max(dStr.defense, 20), 0.7), 0.6, 1.5)
        // defensive tactics: low block reduces shot quality
        if defT.tactics.lowBlock { xg *= 0.88 }
        if attT.tactics.counterAttack && ratio < 1.0 { xg *= 1.12 }
        if defT.tactics.defensiveLine >= 4 { xg *= 1 + Double(defT.tactics.defensiveLine - 3) * 0.05 * (aStr.attack / 65) }
        // long shots from instruction
        if shooter.instruction == .longShots { xg *= 0.7 }
        xg = clamp(xg, 0.01, 0.75)
        if homeBall { home.stats.xg += xg } else { away.stats.xg += xg }
        modify(homeBall, shooter.id) { $0.shots += 1 }
        if homeBall { home.stats.shots += 1 } else { away.stats.shots += 1 }
        let fin = clamp((Double(shooter.attrs[.finishing]) * shooter.effMult - 25) / 60, 0, 1.2)
        let shooterFactor = 0.6 + 0.8 * fin
        let gk = keeper(!homeBall)
        let gkVal = gk != nil ? (gk!.a(.gkReflexes) * 0.4 + gk!.a(.gkHandling) * 0.3 + gk!.a(.gkPositioning) * 0.3) : 20
        let gkNorm = clamp((gkVal - 30) / 60, 0, 1.2)
        let gkFactor = 1.4 - 0.7 * gkNorm
        // blocked / off target / on target
        let pBlock = clamp(0.30 + (dStr.defense - aStr.attack) * 0.002, 0.2, 0.4)
        let pOff = clamp(0.51 - 0.15 * fin + (shooter.instruction == .longShots ? 0.06 : 0), 0.30, 0.55)
        let u = rng.double()
        let creatorName = creatorOK ? creator!.name : ""
        if u < pBlock {
            if homeBall { home.stats.shots += 0 }
            emit(.blocked, homeBall, shooter.id, text: pickText(.blocked, [shooter.name, defT.name]))
            if rng.chance(0.4) { corner(homeBall: homeBall) }
            return
        }
        if u < pBlock + pOff {
            emit(.shotOff, homeBall, shooter.id, text: pickText(.off, [shooter.name, attT.name]))
            return
        }
        // on target
        modify(homeBall, shooter.id) { $0.onTarget += 1 }
        if homeBall { home.stats.onTarget += 1 } else { away.stats.onTarget += 1 }
        let pGoal = clamp(0.225 * (xg / 0.114) * shooterFactor * gkFactor, 0.04, 0.85)
        if rng.chance(pGoal) {
            scoreGoal(homeBall: homeBall, scorer: shooter, assister: creatorOK ? creator : nil, penalty: false, xg: xg)
        } else {
            if let g = gk {
                modify(!homeBall, g.id) { $0.saves += 1; $0.ratingBonus += xg > 0.15 ? 0.35 : 0.18 }
                if homeBall { away.stats.saves += 1 } else { home.stats.saves += 1 }
                emit(.save, !homeBall, g.id, other: shooter.id, text: pickText(xg > 0.15 ? .bigSave : .save, [g.name, shooter.name, creatorName]))
            }
            if rng.chance(0.35) { corner(homeBall: homeBall) }
        }
    }

    func corner(homeBall: Bool) {
        if homeBall { home.stats.corners += 1 } else { away.stats.corners += 1 }
        let t = homeBall ? home : away
        emit(.corner, homeBall, -1, text: "Corner to \(t.name).")
        // corner chance
        if rng.chance(0.07) {
            let header = pick(t) { $0.a(.heading) * 0.5 + $0.a(.jumping) * 0.3 + $0.a(.strength) * 0.2 }
            if let h = header, rng.chance(0.30) {
                modify(homeBall, h.id) { $0.shots += 1; $0.onTarget += 1 }
                if homeBall { home.stats.shots += 1; home.stats.onTarget += 1 } else { away.stats.shots += 1; away.stats.onTarget += 1 }
                scoreGoal(homeBall: homeBall, scorer: h, assister: nil, penalty: false, xg: 0.1, header: true)
            }
        }
    }

    func takePenalty(homeBall: Bool) {
        let t = homeBall ? home : away
        let chosen = t.tactics.penaltyTakerId.flatMap { id in t.pitch.first { $0.id == id } }
        let taker = chosen ?? t.pitch.filter { $0.slotPos != .GK }.max { ($0.a(.finishing) + $0.a(.composure)) < ($1.a(.finishing) + $1.a(.composure)) }
        guard let tk = taker else { return }
        modify(homeBall, tk.id) { $0.shots += 1 }
        if homeBall { home.stats.shots += 1; home.stats.xg += 0.78 } else { away.stats.shots += 1; away.stats.xg += 0.78 }
        let gk = keeper(!homeBall)
        let gkN = gk != nil ? clamp((gk!.a(.gkReflexes) - 40) / 60, 0, 1) : 0
        let p = clamp(0.74 + (tk.a(.composure) + tk.a(.finishing) - 130) * 0.0016 - gkN * 0.08, 0.5, 0.92)
        if rng.chance(p) {
            modify(homeBall, tk.id) { $0.onTarget += 1 }
            if homeBall { home.stats.onTarget += 1 } else { away.stats.onTarget += 1 }
            scoreGoal(homeBall: homeBall, scorer: tk, assister: nil, penalty: true, xg: 0.78)
        } else {
            emit(.penaltyMiss, homeBall, tk.id, text: "\(tk.name) misses the penalty! \(rng.chance(0.5) ? "Saved by \(gk?.name ?? "the keeper")!" : "Dragged wide!")")
            modify(homeBall, tk.id) { $0.ratingBonus -= 0.6 }
            if let g = gk { modify(!homeBall, g.id) { $0.saves += 1; $0.ratingBonus += 0.5 } }
        }
    }

    func scoreGoal(homeBall: Bool, scorer: MatchPlayer, assister: MatchPlayer?, penalty: Bool, xg: Double, header: Bool = false) {
        if homeBall { hg += 1 } else { ag += 1 }
        modify(homeBall, scorer.id) { $0.goals += 1; $0.ratingBonus += 0.9 }
        if let a = assister { modify(homeBall, a.id) { $0.assists += 1; $0.ratingBonus += 0.5 } }
        // concede tracking
        let defIds = (homeBall ? away.pitch : home.pitch).map { $0.id }
        for id in defIds { modify(!homeBall, id) { $0.conceded += 1 } }
        let t = homeBall ? home : away
        let score = "\(home.short) \(hg)-\(ag) \(away.short)"
        let text: String
        if penalty { text = "GOAL! \(scorer.name) converts from the spot! \(score)" }
        else if header { text = "GOAL! \(scorer.name) rises highest and heads it in! \(score)" }
        else { text = pickText(.goal, [scorer.name, assister?.name ?? "", t.name, score]) }
        emit(penalty ? .penaltyGoal : .goal, homeBall, scorer.id, other: assister?.id ?? -1, text: text)
        needsRecalc = true
    }

    func giveCard(isHome: Bool, player: MatchPlayer, forceYellow: Bool = false, forceRed: Bool = false) {
        guard let i = idx(isHome, player.id) else { return }
        if forceRed {
            sendOff(isHome: isHome, index: i, secondYellow: false)
            return
        }
        let already = (isHome ? home.pitch[i].yellow : away.pitch[i].yellow)
        if isHome { home.pitch[i].yellow += 1; home.stats.yellow += 1 } else { away.pitch[i].yellow += 1; away.stats.yellow += 1 }
        emit(.yellow, isHome, player.id, text: "Yellow card for \(player.name).")
        if already >= 1 {
            // second yellow
            sendOff(isHome: isHome, index: i, secondYellow: true)
        }
    }

    func sendOff(isHome: Bool, index i: Int, secondYellow: Bool) {
        var p = isHome ? home.pitch[i] : away.pitch[i]
        p.red = 1; p.off = true; p.ratingBonus -= 1.6
        if isHome { home.pitch.remove(at: i); home.sentOff.append(p); home.stats.red += 1 }
        else { away.pitch.remove(at: i); away.sentOff.append(p); away.stats.red += 1 }
        emit(.red, isHome, p.id, text: secondYellow ? "Second yellow! \(p.name) is sent off!" : "RED CARD! \(p.name) is sent off for a reckless challenge!")
        // if keeper sent off, put a sub keeper in if there is one
        if p.slotPos == .GK {
            if let b = (isHome ? home.bench : away.bench).firstIndex(where: { $0.natural == .GK }),
               (isHome ? home.subsUsed : away.subsUsed) < 5 {
                // sacrifice an outfield player
                if let victim = (isHome ? home.pitch : away.pitch).filter({ $0.slotPos != .GK }).min(by: { $0.overall < $1.overall }) {
                    substitute(isHome: isHome, outId: victim.id, benchIndex: b, announce: true)
                }
            } else if var f = (isHome ? home.pitch : away.pitch).filter({ $0.slotPos != .GK }).max(by: { $0.attrs[.gkReflexes] < $1.attrs[.gkReflexes] }) {
                modify(isHome, f.id) { $0.slotPos = .GK; $0.fitModifier = 0.35 }
                f.slotPos = .GK
            }
        }
        needsRecalc = true
    }

    func miscEvents(homeBall: Bool) {
        // fouls
        if rng.chance(0.235 * intensity) {
            let foulerTeamHome = !homeBall
            let t = foulerTeamHome ? home : away
            let aggr = (t.tactics.pressing >= 4 ? 1.15 : 1.0) * (t.tactics.highPress ? 1.1 : 1.0)
            if let f = pick(t, weights: { (110 - $0.a(.tackling) * 0.3 - $0.a(.composure) * 0.2) * ($0.personality == .temperamental ? 1.5 : 1.0) * ($0.instruction == .tackleHarder ? 1.6 : 1.0) }) {
                modify(foulerTeamHome, f.id) { $0.fouls += 1 }
                if foulerTeamHome { home.stats.fouls += 1 } else { away.stats.fouls += 1 }
                if commentary { emit(.foul, foulerTeamHome, f.id, text: pickText(.foul, [f.name, (homeBall ? home : away).name])) }
                let pCard = 0.13 * aggr * (f.personality == .temperamental ? 1.6 : 1.0) * (f.yellow >= 1 ? 0.3 : 1.0)
                if rng.chance(pCard) { giveCard(isHome: foulerTeamHome, player: f) }
                else if rng.chance(0.0012) { giveCard(isHome: foulerTeamHome, player: f, forceRed: true) }
            }
        }
        // injuries
        if rng.chance(0.0016) {
            let h = rng.chance(0.5)
            let t = h ? home : away
            if let p = pick(t, weights: { (1.0 + Double($0.injuryProne) / 10) * (2.0 - $0.energy / 80) }), !p.injured {
                modify(h, p.id) { $0.injured = true }
                emit(.injury, h, p.id, text: "\(p.name) goes down injured and needs treatment...")
                // forced substitution if possible
                if (h ? home.subsUsed : away.subsUsed) < 5, let b = bestBenchIndex(h, replacing: p) {
                    substitute(isHome: h, outId: p.id, benchIndex: b)
                }
            }
        }
    }

    // MARK: substitutions

    func bestBenchIndex(_ isHome: Bool, replacing p: MatchPlayer) -> Int? {
        let bench = isHome ? home.bench : away.bench
        let cands = bench.enumerated().filter { $0.element.natural.line == p.slotPos.line || ($0.element.natural.line != .gk && p.slotPos.line != .gk) }
        let best = cands.max { x, y in
            let rx = x.element.attrs.rating(at: p.slotPos) * x.element.effMult * (x.element.natural == p.slotPos ? 1.0 : 0.93)
            let ry = y.element.attrs.rating(at: p.slotPos) * y.element.effMult * (y.element.natural == p.slotPos ? 1.0 : 0.93)
            return rx < ry
        }
        if p.slotPos == .GK, let b = best, b.element.natural != .GK { return nil }
        return best?.offset
    }

    @discardableResult
    func substitute(isHome: Bool, outId: Int, benchIndex: Int, announce: Bool = true) -> Bool {
        let used = isHome ? home.subsUsed : away.subsUsed
        guard used < 5 else { return false }
        let pitch = isHome ? home.pitch : away.pitch
        let bench = isHome ? home.bench : away.bench
        guard let oi = pitch.firstIndex(where: { $0.id == outId }), benchIndex < bench.count else { return false }
        var outP = pitch[oi]
        var inP = bench[benchIndex]
        inP.slotPos = outP.slotPos
        inP.depthShift = outP.depthShift
        inP.started = false
        inP.fitModifier = inP.natural == inP.slotPos ? 1.0 : max(0.6, 1 - Position.distance(inP.natural, inP.slotPos) * 0.32)
        if inP.slotPos == .GK && inP.natural != .GK { inP.fitModifier = 0.3 }
        outP.off = true
        if isHome {
            home.pitch[oi] = inP; home.bench.remove(at: benchIndex); home.subsUsed += 1; home.usedSubs.append(outP)
        } else {
            away.pitch[oi] = inP; away.bench.remove(at: benchIndex); away.subsUsed += 1; away.usedSubs.append(outP)
        }
        emit(.sub, isHome, inP.id, other: outP.id, text: "Substitution: \(inP.name) replaces \(outP.name).")
        needsRecalc = true
        return true
    }

    /// Simple AI manager for the team: fatigue subs, tactical reactions. `isUserControlled` skips for the user.
    func autoManage(isHome: Bool, skipSubs: Bool = false) {
        let t = isHome ? home : away
        let scoreDiff = isHome ? hg - ag : ag - hg
        let playedMin = minute - (minute > firstHalfEnd ? s1 : 0)
        if !skipSubs && playedMin >= 55 && t.subsUsed < 5 && minute % 2 == 0 {
            let limit = playedMin < 62 ? 1 : (playedMin < 70 ? 2 : (playedMin < 78 ? 3 : (playedMin < 84 ? 4 : 5)))
            if t.subsUsed < limit {
                // choose tiredest outfield player below threshold, or tactical sub
                var cand = t.pitch.filter { $0.slotPos != .GK }.min { $0.energy < $1.energy }
                if scoreDiff < 0 && playedMin >= 60, let d = t.pitch.filter({ $0.slotPos.line == .def && $0.slotPos != .GK }).min(by: { $0.overall < $1.overall }),
                   t.bench.contains(where: { $0.natural.line == .att }) {
                    // swap a defender for a forward
                    if let bi = t.bench.indices.filter({ t.bench[$0].natural.line == .att }).max(by: { t.bench[$0].overall < t.bench[$1].overall }) {
                        substituteTactical(isHome, out: d, bi)
                        return
                    }
                }
                if scoreDiff > 0 && playedMin >= 75, let f = t.pitch.filter({ $0.slotPos.line == .att }).min(by: { $0.energy < $1.energy }),
                   let bi = t.bench.indices.filter({ t.bench[$0].natural.line == .def }).max(by: { t.bench[$0].overall < t.bench[$1].overall }) {
                    substituteTactical(isHome, out: f, bi); return
                }
                if let c = cand, (c.energy < 84 || rng.chance(0.12)), let b = bestBenchIndex(isHome, replacing: c) { substitute(isHome: isHome, outId: c.id, benchIndex: b); cand = nil }
            }
        }
        // mentality changes
        if minute == 60 || minute == 75 {
            var tt = isHome ? home.tactics : away.tactics
            if scoreDiff < 0 && tt.mentality.rawValue < 2 && playedMin >= 60 { tt.mentality = Mentality(rawValue: tt.mentality.rawValue + 1)!; setTactics(isHome, tt) }
            else if scoreDiff > 0 && tt.mentality.rawValue > -1 && playedMin >= 70 { tt.mentality = Mentality(rawValue: tt.mentality.rawValue - 1)!; setTactics(isHome, tt) }
        }
    }

    func substituteTactical(_ isHome: Bool, out: MatchPlayer, _ bi: Int) {
        let bench = isHome ? home.bench : away.bench
        guard bi < bench.count else { return }
        // put bench player into the departing player's slot
        substitute(isHome: isHome, outId: out.id, benchIndex: bi)
    }

    func setTactics(_ isHome: Bool, _ t: Tactics) {
        if isHome { home.tactics = t } else { away.tactics = t }
        needsRecalc = true
        emit(.note, isHome, -1, text: "\(isHome ? home.name : away.name) alter their approach.")
    }

    // MARK: results

    var cachedReport: MatchReport?
    func buildReport(date: GameDate) -> MatchReport {
        if finished, let c = cachedReport { return c }
        var hStats = home.stats, aStats = away.stats
        let totalPoss = max(homePoss + awayPoss, 1)
        hStats.possession = homePoss / totalPoss * 100
        aStats.possession = 100 - hStats.possession
        var lines: [PlayerMatchLine] = []
        func rate(_ p: MatchPlayer, isHome: Bool) -> Double {
            let gf = isHome ? hg : ag, ga = isHome ? ag : hg
            var r = 6.0 + p.ratingBonus
            r += Double(p.onTarget) * 0.12 + Double(p.shots - p.onTarget) * 0.02 + Double(p.tackles) * 0.12 + Double(p.keyPasses) * 0.1
            r -= Double(p.fouls) * 0.05
            r -= Double(p.yellow) * 0.3
            if gf > ga { r += 0.3 } else if gf < ga { r -= 0.25 }
            switch p.slotPos.line {
            case .gk: r += ga == 0 ? 0.6 : -Double(min(ga, 4)) * 0.18
            case .def: r += ga == 0 ? 0.45 : -Double(min(ga, 4)) * 0.14
            case .mid: r += ga == 0 ? 0.2 : 0
            case .att: break
            }
            // ability influence: strong players tend to be rated slightly higher
            r += (Double(p.overall) - 65) * 0.012
            r += rng.gauss(0, 0.28)
            if p.minutesOn < 25 { r = 6 + (r - 6) * 0.5 }
            return clamp((r * 10).rounded() / 10, 3.0, 10.0)
        }
        for (isHome, team) in [(true, home), (false, away)] {
            for p in team.allUsed {
                lines.append(PlayerMatchLine(id: p.id, name: p.name, pos: p.slotPos, home: isHome, rating: rate(p, isHome: isHome), goals: p.goals, assists: p.assists,
                                             shots: p.shots, yellow: p.yellow, red: p.red, minutes: p.minutesOn, saves: p.saves, started: p.started, injured: p.injured))
            }
        }
        let motm = lines.max { $0.rating + Double($0.goals) * 0.01 < $1.rating + Double($1.goals) * 0.01 }?.id ?? -1
        var analysis: [String] = []
        if hStats.xg > aStats.xg + 0.7 && ag >= hg { analysis.append("\(home.name) created the better chances (xG \(Fmt.dec(hStats.xg, 1)) vs \(Fmt.dec(aStats.xg, 1))) but couldn't turn that into a win.") }
        if aStats.xg > hStats.xg + 0.7 && hg >= ag { analysis.append("\(away.name) created the better chances (xG \(Fmt.dec(aStats.xg, 1)) vs \(Fmt.dec(hStats.xg, 1))) but were undone on the day.") }
        if hStats.possession > 58 { analysis.append("\(home.name) dominated possession (\(Int(hStats.possession))%).") }
        else if hStats.possession < 42 { analysis.append("\(away.name) dominated possession (\(Int(aStats.possession))%).") }
        if home.stats.red + away.stats.red > 0 { analysis.append("A red card changed the shape of the match.") }
        if abs(hg - ag) >= 3 { analysis.append("A comprehensive result — the winners were superior in every area.") }
        if hg == 0 && ag == 0 { analysis.append("A tight contest with few clear-cut openings.") }
        if analysis.isEmpty { analysis.append("An evenly contested match decided by small margins.") }
        let rep = MatchReport(id: fixtureId, homeId: home.clubId, awayId: away.clubId, hg: hg, ag: ag, events: events, homeStats: hStats, awayStats: aStats,
                           lines: lines, attendance: attendance, motm: motm, analysis: analysis, homeFormation: home.tactics.formation.rawValue, awayFormation: away.tactics.formation.rawValue, date: date)
        if finished { cachedReport = rep }
        return rep
    }

    func playToEnd() { while !finished { autoManage(isHome: true); autoManage(isHome: false); step() } }
}

// MARK: - Commentary

enum CommentKind { case goal, save, bigSave, off, blocked, tackle, offside, foul }

extension MatchEngine {
    func pickText(_ k: CommentKind, _ a: [String]) -> String {
        func g(_ i: Int) -> String { i < a.count ? a[i] : "" }
        let opts: [String]
        switch k {
        case .goal:
            let asst = g(1).isEmpty ? "" : " Set up by \(g(1))."
            opts = ["GOAL! \(g(0)) finds the net!\(asst) \(g(3))",
                    "It's in! \(g(0)) breaks the deadlock for \(g(2))!\(asst) \(g(3))",
                    "GOAL for \(g(2))! \(g(0)) makes no mistake!\(asst) \(g(3))",
                    "What a finish from \(g(0))!\(asst) \(g(3))",
                    "\(g(0)) smashes it home!\(asst) \(g(3))"]
        case .save:
            opts = ["\(g(0)) gathers \(g(1))'s effort comfortably.", "Routine save by \(g(0)) from \(g(1)).", "\(g(0)) tips \(g(1))'s shot round the post."]
        case .bigSave:
            opts = ["What a save from \(g(0))! \(g(1)) looked certain to score!", "\(g(0)) stands tall and denies \(g(1)) at point-blank range!", "Brilliant reflexes from \(g(0)) to keep out \(g(1))!"]
        case .off:
            opts = ["\(g(0)) drags his shot wide.", "\(g(0)) fires over the bar.", "\(g(0)) shoots from distance — comfortably off target.", "Chance for \(g(1))! \(g(0)) can't keep it down."]
        case .blocked:
            opts = ["\(g(0))'s shot is blocked by a defender.", "Great block to deny \(g(0))!", "\(g(1)) throw themselves in front of \(g(0))'s effort."]
        case .tackle:
            opts = ["\(g(0)) makes a crucial tackle on \(g(1)).", "\(g(0)) reads the pass and cuts it out.", "Good defending from \(g(0)) to snuff out the danger."]
        case .offside:
            opts = ["\(g(0)) is flagged offside.", "The flag goes up — \(g(0)) was a yard offside.", "\(g(1)) catch \(g(0)) offside."]
        case .foul:
            opts = ["Foul by \(g(0)).", "\(g(0)) clatters into an opponent — free kick to \(g(1)).", "The referee penalises \(g(0))."]
        }
        return opts[rng.int(0...(opts.count - 1))]
    }
}
