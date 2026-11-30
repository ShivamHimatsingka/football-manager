import SwiftUI

/// Mini pitch preview of a formation.
struct FormationThumb: View {
    let slots: [TacticSlot]
    var selected = false
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4), with: .color(Color(red: 0.12, green: 0.42, blue: 0.22)))
            var line = Path()
            line.addRect(CGRect(x: 3, y: 3, width: size.width - 6, height: size.height - 6))
            line.move(to: CGPoint(x: 3, y: size.height / 2)); line.addLine(to: CGPoint(x: size.width - 3, y: size.height / 2))
            ctx.stroke(line, with: .color(.white.opacity(0.4)), lineWidth: 0.8)
            for s in slots {
                let p = CGPoint(x: s.x * size.width, y: (1 - s.y) * size.height * 0.92 + size.height * 0.04)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3.4, y: p.y - 3.4, width: 6.8, height: 6.8)), with: .color(s.pos == .GK ? .yellow : .white))
            }
        }
        .frame(width: 56, height: 76)
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(selected ? Theme.accent : Color.primary.opacity(0.12), lineWidth: selected ? 2.5 : 1))
    }
}

struct ShapeInfo {
    var def = 0, mid = 0, att = 0, gk = 0
    var lineAvg: [Line: Double] = [:]
    var xiAvg = 0.0
    var outOfPosition = 0
    var empty = 0
    var unavailable = 0
    var issues: [String] = []
}

struct TacticsEditor: View {
    @EnvironmentObject var store: GameStore
    @State private var editShape = false
    @State private var showPicker = false
    @State private var showSave = false
    @State private var saveName = ""
    @State private var dragStart: Tactics?
    @State private var hoverSlot: Int?

    var body: some View {
        let w = store.w
        let c = w.userClub
        HStack(alignment: .top, spacing: 14) {
            leftColumn(w, c).frame(maxWidth: 580)
            rightColumn(w, c).frame(minWidth: 380)
        }
        .alert("Save formation", isPresented: $showSave) {
            TextField("Name (e.g. My 3-4-3)", text: $saveName)
            Button("Save") { saveCurrent() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Saves the current shape so you can reuse it in any match.") }
    }

    // MARK: - Left: shape toolbar, pitch, analysis
    func leftColumn(_ w: World, _ c: Club) -> some View {
        let info = analyse(w, c)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button { showPicker.toggle() } label: {
                    HStack(spacing: 6) { Image(systemName: "rectangle.split.3x3"); Text(c.tactics.shapeName).fontWeight(.semibold); Image(systemName: "chevron.down").font(.caption) }
                }.popover(isPresented: $showPicker, arrowEdge: .bottom) { picker(w, c) }
                Toggle(isOn: $editShape) { Label("Edit shape", systemImage: "hand.draw") }.toggleStyle(.button)
                    .help("Drag positions to build your own shape. Tap a position to cycle its role.")
                Button("Auto-pick XI") { store.mutate { AIManager.autoPickLineup(&$0, clubId: $0.userClubId) } }
                Menu {
                    Button("Reset to nearest preset") { resetShape(c) }
                    Button("Mirror left ↔ right") { transformShape { slots in slots.map { var s = $0; s.x = 1 - s.x; return s } } }
                    Button("Push everyone up") { transformShape { $0.map { var s = $0; if s.pos != .GK { s.y = min(0.95, s.y + 0.05) }; return s } } }
                    Button("Drop everyone deeper") { transformShape { $0.map { var s = $0; if s.pos != .GK { s.y = max(0.1, s.y - 0.05) }; return s } } }
                    Divider()
                    Button("Save current shape…") { saveName = c.tactics.customName ?? c.tactics.derivedName; showSave = true }
                    Button("Clear starting XI", role: .destructive) { store.mutate { $0.clubs[$0.userClubId]!.lineup = Array(repeating: -1, count: $0.club($0.userClubId).tactics.slots.count) } }
                } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).frame(width: 34)
                Spacer()
                Text("Chemistry \(Int(c.chemistry))%").font(.caption).foregroundStyle(.secondary)
            }
            pitch(w, c).aspectRatio(0.72, contentMode: .fit)
            if editShape { Label("Shape editing: drag a position to move it, tap it to change its role. Higher positions attack more and defend less; deeper ones the opposite.", systemImage: "info.circle").font(.caption).foregroundStyle(Theme.accent) }
            analysisPanel(info)
        }
    }

    func picker(_ w: World, _ c: Club) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PRESET FORMATIONS").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(70), spacing: 8), count: 4), spacing: 10) {
                ForEach(FormationKind.presets) { f in
                    Button { applyPreset(f); showPicker = false } label: {
                        VStack(spacing: 4) { FormationThumb(slots: f.slots, selected: c.tactics.formation == f); Text(f.rawValue).font(.caption.weight(.semibold)) }
                    }.buttonStyle(.plain)
                }
            }
            if let saved = c.savedFormations, !saved.isEmpty {
                Divider()
                Text("MY FORMATIONS").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(70), spacing: 8), count: 4), spacing: 10) {
                    ForEach(saved) { sf in
                        Button { applySaved(sf); showPicker = false } label: {
                            VStack(spacing: 4) { FormationThumb(slots: sf.slots, selected: c.tactics.formation == .custom && c.tactics.customName == sf.name); Text(sf.name).font(.caption.weight(.semibold)).lineLimit(1) }
                        }.buttonStyle(.plain)
                        .contextMenu { Button("Delete", role: .destructive) { store.mutate { $0.clubs[$0.userClubId]!.savedFormations?.removeAll { $0.id == sf.id } } } }
                    }
                }
            }
            Divider()
            Button { editShape = true; showPicker = false } label: { Label("Build a custom shape…", systemImage: "hand.draw") }
        }.padding(14).frame(width: 340)
    }

    // MARK: - Pitch
    func pitch(_ w: World, _ c: Club) -> some View {
        GeometryReader { g in
            ZStack {
                PitchBackground()
                ForEach(Array(c.tactics.slots.enumerated()), id: \.offset) { i, s in
                    let pid = i < c.lineup.count ? c.lineup[i] : -1
                    slotView(i, s, w.players[pid], w, g.size)
                        .position(x: s.x * g.size.width, y: (1 - s.y) * g.size.height * 0.92 + g.size.height * 0.04)
                }
            }.coordinateSpace(name: "pitch")
        }
    }

    func fitColor(_ p: Player?, _ pos: Position, _ w: World) -> Color {
        guard let p else { return .gray }
        if !p.isAvailable(w.date) { return Theme.bad }
        let f = p.fit(at: pos)
        return f >= 0.999 ? Theme.good : (f >= 0.88 ? Theme.warn : Theme.bad)
    }

    @ViewBuilder func slotView(_ i: Int, _ s: TacticSlot, _ p: Player?, _ w: World, _ size: CGSize) -> some View {
        let base = VStack(spacing: 1) {
            ZStack {
                Circle().fill(p == nil ? Color.black.opacity(0.4) : Color.white).frame(width: 40, height: 40)
                    .overlay(Circle().stroke(fitColor(p, s.pos, w), lineWidth: 3))
                    .overlay(Circle().stroke(hoverSlot == i ? Theme.gold : .clear, lineWidth: 3).padding(-4))
                if let p { Text("\(Int(p.rating(at: s.pos)))").font(.system(size: 14, weight: .heavy)).foregroundStyle(.black) }
                else { Text(s.pos.rawValue).font(.system(size: 9, weight: .bold)).foregroundStyle(.white) }
                Text(s.pos.rawValue).font(.system(size: 8, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 3).background(Color.black.opacity(0.7)).clipShape(Capsule()).offset(x: 17, y: -17)
                if let p, p.instruction != .none { Image(systemName: "bolt.fill").font(.system(size: 8)).foregroundStyle(Theme.gold).offset(x: -17, y: -17) }
                if let p, !p.isAvailable(w.date) { Image(systemName: "cross.case.fill").font(.system(size: 9)).foregroundStyle(Theme.bad).offset(x: -17, y: 17) }
            }
            Text(p?.shortName ?? "Empty").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white).shadow(radius: 1).lineLimit(1).frame(maxWidth: 84)
            if let p, p.position != s.pos && !p.altPositions.contains(s.pos) { Text("out of position").font(.system(size: 8)).foregroundStyle(Theme.warn) }
        }
        if editShape {
            base.contentShape(Rectangle())
                .onTapGesture { cycleRole(i) }
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("pitch")).onChanged { v in moveSlot(i, to: v.location, size: size) }.onEnded { _ in commitShapeDrag() })
                .contextMenu { roleMenu(i) }
        } else {
            base.draggable(p != nil ? "\(p!.id)" : "-1")
                .dropDestination(for: String.self, action: { items, _ in
                    guard let id = items.first.flatMap({ Int($0) }), id >= 0 else { return false }
                    store.mutate { place(&$0, id, in: i) }; return true
                }, isTargeted: { hoverSlot = $0 ? i : (hoverSlot == i ? nil : hoverSlot) })
                .contextMenu {
                    roleMenu(i)
                    if let p { Menu("Instruction") { ForEach(PlayerInstruction.allCases) { ins in Button(ins.rawValue) { store.mutate { $0.players[p.id]!.instruction = ins } } } }
                        Button("Remove from XI") { store.mutate { $0.clubs[$0.userClubId]!.lineup[i] = -1 } } }
                }
        }
    }

    @ViewBuilder func roleMenu(_ i: Int) -> some View {
        Menu("Change role") { ForEach(Position.allCases) { pos in Button(pos.fullName) { setRole(i, pos) } } }
    }

    // MARK: - Shape editing
    func moveSlot(_ i: Int, to loc: CGPoint, size: CGSize) {
        guard size.width > 10, size.height > 10 else { return }
        if dragStart == nil { dragStart = store.w.userClub.tactics }
        let nx = clamp(Double(loc.x / size.width), 0.06, 0.94)
        let raw = 1 - Double((loc.y - 0.04 * size.height) / (0.92 * size.height))
        let isGK = store.w.userClub.tactics.slots[i].pos == .GK
        let ny = isGK ? clamp(raw, 0.02, 0.12) : clamp(raw, 0.12, 0.95)
        store.mutate { w in
            let uid = w.userClubId
            w.clubs[uid]!.tactics.slots[i].x = nx; w.clubs[uid]!.tactics.slots[i].y = ny
            if w.clubs[uid]!.tactics.formation != .custom { w.clubs[uid]!.tactics.formation = .custom; w.clubs[uid]!.tactics.customName = nil }
        }
    }
    func commitShapeDrag() {
        guard let old = dragStart else { return }
        dragStart = nil
        store.mutate { w in Decisions.tacticsChanged(&w, old: old, new: w.club(w.userClubId).tactics) }
    }
    func transformShape(_ f: ([TacticSlot]) -> [TacticSlot]) {
        store.tac { w in
            let uid = w.userClubId
            w.clubs[uid]!.tactics.slots = f(w.clubs[uid]!.tactics.slots); w.clubs[uid]!.tactics.formation = .custom; w.clubs[uid]!.tactics.customName = nil
        }
    }
    func setRole(_ i: Int, _ pos: Position) {
        store.tac { w in
            let uid = w.userClubId
            w.clubs[uid]!.tactics.slots[i].pos = pos
            let def = pos.coord.y
            // keep the player where he is, unless the new role clearly belongs elsewhere on the pitch
            if abs(w.clubs[uid]!.tactics.slots[i].y - def) > 0.3 { w.clubs[uid]!.tactics.slots[i].y = def }
            w.clubs[uid]!.tactics.formation = .custom; w.clubs[uid]!.tactics.customName = nil
            AIManager.refitLineup(&w, clubId: uid)
        }
    }
    func cycleRole(_ i: Int) {
        let cur = store.w.userClub.tactics.slots[i].pos
        let groups: [[Position]] = [[.LB, .CB, .RB], [.LM, .CDM, .CM, .CAM, .RM], [.LW, .ST, .RW]]
        guard let g = groups.first(where: { $0.contains(cur) }), let k = g.firstIndex(of: cur) else { return }
        setRole(i, g[(k + 1) % g.count])
    }
    func applyPreset(_ f: FormationKind) {
        store.tac { w in
            let uid = w.userClubId
            w.clubs[uid]!.tactics.setFormation(f)
            AIManager.refitLineup(&w, clubId: uid)
        }
    }
    func applySaved(_ sf: SavedFormation) {
        store.tac { w in
            let uid = w.userClubId
            w.clubs[uid]!.tactics.slots = sf.slots; w.clubs[uid]!.tactics.formation = .custom; w.clubs[uid]!.tactics.customName = sf.name
            AIManager.refitLineup(&w, clubId: uid)
        }
    }
    func resetShape(_ c: Club) {
        let name = c.tactics.derivedName
        let match = FormationKind.presets.first { $0.rawValue == name } ?? .f433
        applyPreset(match)
    }
    func saveCurrent() {
        let name = saveName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        store.mutate { w in
            let uid = w.userClubId
            var list = w.clubs[uid]!.savedFormations ?? []
            let slots = w.clubs[uid]!.tactics.slots
            if let k = list.firstIndex(where: { $0.name == name }) { list[k].slots = slots } else { list.append(SavedFormation(id: (list.map { $0.id }.max() ?? 0) + 1, name: name, slots: slots)) }
            w.clubs[uid]!.savedFormations = list
            w.clubs[uid]!.tactics.customName = name; w.clubs[uid]!.tactics.formation = .custom
        }
        store.say("Saved “\(name)”. Find it under My Formations.")
    }

    // MARK: - Analysis
    func analyse(_ w: World, _ c: Club) -> ShapeInfo {
        var info = ShapeInfo()
        var sums: [Line: (Double, Int)] = [:]
        var total = 0.0, n = 0
        for (i, s) in c.tactics.slots.enumerated() {
            switch s.pos.line { case .gk: info.gk += 1; case .def: info.def += 1; case .mid: info.mid += 1; case .att: info.att += 1 }
            guard i < c.lineup.count, let p = w.players[c.lineup[i]] else { info.empty += 1; continue }
            if !p.isAvailable(w.date) { info.unavailable += 1 }
            if p.fit(at: s.pos) < 0.999 { info.outOfPosition += 1 }
            let r = p.rating(at: s.pos)
            let cur = sums[s.pos.line] ?? (0, 0); sums[s.pos.line] = (cur.0 + r, cur.1 + 1)
            total += r; n += 1
        }
        for (k, v) in sums { info.lineAvg[k] = v.0 / Double(v.1) }
        info.xiAvg = n > 0 ? total / Double(n) : 0
        if info.gk != 1 { info.issues.append(info.gk == 0 ? "No goalkeeper in this shape." : "More than one goalkeeper slot.") }
        if info.def < 3 { info.issues.append("Fewer than three defenders – very exposed.") }
        if info.att == 0 && info.mid < 4 { info.issues.append("No forwards and a thin midfield – little goal threat.") }
        if info.empty > 0 { info.issues.append("\(info.empty) empty position(s) – drag players in or use Auto-pick.") }
        if info.unavailable > 0 { info.issues.append("\(info.unavailable) selected player(s) injured or suspended.") }
        if info.outOfPosition > 2 { info.issues.append("\(info.outOfPosition) players out of position.") }
        return info
    }

    func analysisPanel(_ info: ShapeInfo) -> some View {
        Panel(title: "Shape analysis", icon: "chart.bar.doc.horizontal") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 18) {
                    StatTile(title: "Structure", value: "\(info.def)-\(info.mid)-\(info.att)")
                    StatTile(title: "XI rating", value: info.xiAvg > 0 ? Fmt.dec(info.xiAvg, 1) : "–")
                    StatTile(title: "Out of position", value: "\(info.outOfPosition)", color: info.outOfPosition > 2 ? Theme.warn : .primary)
                }
                ForEach([(Line.def, "Defence"), (Line.mid, "Midfield"), (Line.att, "Attack")], id: \.1) { line, name in
                    HStack { Text(name).font(.caption).frame(width: 64, alignment: .leading)
                        MeterBar(value: ((info.lineAvg[line] ?? 0) - 40) / 55, color: Theme.ratingColor(Int(info.lineAvg[line] ?? 0)), height: 6)
                        Text(info.lineAvg[line].map { "\(Int($0))" } ?? "–").font(.caption.monospacedDigit()).frame(width: 28, alignment: .trailing) }
                }
                ForEach(info.issues, id: \.self) { Label($0, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(Theme.warn) }
                if info.issues.isEmpty { Label("Shape looks balanced.", systemImage: "checkmark.seal.fill").font(.caption).foregroundStyle(Theme.good) }
            }
        }
    }

    // MARK: - Right column
    func rightColumn(_ w: World, _ c: Club) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                assistantPanel(w, c)
                Panel(title: "Style presets") {
                    HStack { ForEach(PlayStyle.allCases) { s in Button(s.rawValue) { store.tac { $0.clubs[$0.userClubId]!.tactics.applyStyle(s) } }.controlSize(.small) } }
                }
                Panel(title: "Team instructions") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Mentality", selection: Binding(get: { c.tactics.mentality }, set: { m in store.tac { $0.clubs[$0.userClubId]!.tactics.mentality = m } })) { ForEach(Mentality.allCases) { Text($0.label).tag($0) } }
                        Picker("Passing", selection: Binding(get: { c.tactics.passing }, set: { m in store.tac { $0.clubs[$0.userClubId]!.tactics.passing = m } })) { ForEach(PassingStyle.allCases) { Text($0.label).tag($0) } }
                        slider("Defensive line", c.tactics.defensiveLine) { v in store.tac { $0.clubs[$0.userClubId]!.tactics.defensiveLine = v } }
                        slider("Pressing intensity", c.tactics.pressing) { v in store.tac { $0.clubs[$0.userClubId]!.tactics.pressing = v } }
                        slider("Passing tempo", c.tactics.tempo) { v in store.tac { $0.clubs[$0.userClubId]!.tactics.tempo = v } }
                        slider("Width", c.tactics.width) { v in store.tac { $0.clubs[$0.userClubId]!.tactics.width = v } }
                        Toggle("Counter-attacking", isOn: Binding(get: { c.tactics.counterAttack }, set: { v in store.tac { $0.clubs[$0.userClubId]!.tactics.counterAttack = v } }))
                        Toggle("Possession-based play", isOn: Binding(get: { c.tactics.possessionPlay }, set: { v in store.tac { $0.clubs[$0.userClubId]!.tactics.possessionPlay = v } }))
                        Toggle("Direct football", isOn: Binding(get: { c.tactics.directFootball }, set: { v in store.tac { $0.clubs[$0.userClubId]!.tactics.directFootball = v } }))
                        Toggle("High pressing", isOn: Binding(get: { c.tactics.highPress }, set: { v in store.tac { $0.clubs[$0.userClubId]!.tactics.highPress = v } }))
                        Toggle("Low block", isOn: Binding(get: { c.tactics.lowBlock }, set: { v in store.tac { $0.clubs[$0.userClubId]!.tactics.lowBlock = v } }))
                    }
                }
                setPiecePanel(w, c)
                Panel(title: "Squad (drag onto the pitch)") {
                    VStack(spacing: 1) {
                        ForEach(w.squad(of: c.id).sorted { ($0.position.line.rawValue, -$0.overall) < ($1.position.line.rawValue, -$1.overall) }) { p in
                            let inXI = c.lineup.contains(p.id), onBench = c.bench.contains(p.id)
                            HStack(spacing: 6) {
                                PosTag(pos: p.position); Text(p.name).font(.callout).lineLimit(1)
                                if inXI { Pill(text: "XI", color: Theme.accent) } else if onBench { Pill(text: "SUB", color: Theme.warn) }
                                Spacer()
                                if p.isInjured(w.date) { Image(systemName: "cross.case.fill").foregroundStyle(Theme.bad).font(.caption) }
                                if p.suspended > 0 { Image(systemName: "hand.raised.fill").foregroundStyle(Theme.warn).font(.caption) }
                                Text("\(Int(p.fitness))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                RatingBadge(value: p.overall)
                            }.padding(.vertical, 2).padding(.horizontal, 4).opacity(p.isAvailable(w.date) ? 1 : 0.5)
                            .draggable("\(p.id)")
                            .contextMenu { Button(onBench ? "Remove from bench" : "Add to bench") { store.mutate { toggleBench(&$0, p.id) } } }
                        }
                    }
                }
                Panel(title: "Bench (\(c.bench.count))") {
                    HStack { ForEach(c.bench, id: \.self) { id in if let p = w.players[id] { VStack(spacing: 1) { PosTag(pos: p.position); Text(p.shortName).font(.system(size: 9)).lineLimit(1) } } } }
                        .dropDestination(for: String.self) { items, _ in if let id = items.first.flatMap({ Int($0) }) { store.mutate { toggleBench(&$0, id, forceAdd: true) } }; return true }
                        .frame(minHeight: 36)
                }
            }
        }
    }

    func slider(_ title: String, _ value: Int, _ set: @escaping (Int) -> Void) -> some View {
        HStack { Text(title).frame(width: 130, alignment: .leading); Slider(value: Binding(get: { Double(value) }, set: { set(Int($0.rounded())) }), in: 1...5, step: 1); Text("\(value)").frame(width: 18).monospacedDigit() }
    }

    func setPiecePanel(_ w: World, _ c: Club) -> some View {
        let xi = c.lineup.compactMap { w.players[$0] }
        return Panel(title: "Set pieces & leadership", icon: "flag") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Captain", selection: Binding(get: { c.tactics.captainId ?? -1 }, set: { id in store.mutate { $0.clubs[$0.userClubId]!.tactics.captainId = id < 0 ? nil : id } })) {
                    Text("Automatic").tag(-1); ForEach(w.squad(of: c.id)) { Text("\($0.name) (\($0.personality.rawValue))").tag($0.id) }
                }
                Picker("Penalty taker", selection: Binding(get: { c.tactics.penaltyTakerId ?? -1 }, set: { id in store.mutate { $0.clubs[$0.userClubId]!.tactics.penaltyTakerId = id < 0 ? nil : id } })) {
                    Text("Best finisher on the pitch").tag(-1); ForEach(xi) { Text($0.name).tag($0.id) }
                }
                Text("A leader or determined captain lifts team chemistry. Choosing a poor penalty taker costs goals.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Assistant advice
    func assistantPanel(_ w: World, _ c: Club) -> some View {
        let adv = AssistantAdvice.suggest(w)
        return Panel(title: "Assistant manager", icon: "person.fill.questionmark") {
            if let a = adv {
                VStack(alignment: .leading, spacing: 6) {
                    Text(a.headline).font(.callout.weight(.semibold))
                    Text(a.reasoning).font(.caption).foregroundStyle(.secondary)
                    HStack { Button("Apply suggestion") { store.tac { AssistantAdvice.apply(a, &$0) }; store.say("Applied: \(a.summary)") }.buttonStyle(.borderedProminent).tint(Theme.accent).controlSize(.small); Text(a.summary).font(.caption).foregroundStyle(.secondary) }
                }
            } else { Text("No fixture coming up – nothing to prepare for.").font(.caption).foregroundStyle(.secondary) }
        }
    }

    // MARK: - lineup helpers
    func toggleBench(_ w: inout World, _ id: Int, forceAdd: Bool = false) {
        let uid = w.userClubId
        var c = w.club(uid)
        if let i = c.lineup.firstIndex(of: id) { c.lineup[i] = -1 }
        if let i = c.bench.firstIndex(of: id), !forceAdd { c.bench.remove(at: i) } else if !c.bench.contains(id) && c.bench.count < 9 { c.bench.append(id) }
        w.clubs[uid] = c
    }

    func place(_ w: inout World, _ pid: Int, in slot: Int) {
        let uid = w.userClubId
        var c = w.club(uid)
        guard slot < c.lineup.count, w.players[pid]?.clubId == uid else { return }
        let old = c.lineup[slot]
        if let from = c.lineup.firstIndex(of: pid) { c.lineup[from] = old; c.lineup[slot] = pid }
        else {
            c.lineup[slot] = pid
            if let b = c.bench.firstIndex(of: pid) { if old >= 0 { c.bench[b] = old } else { c.bench.remove(at: b) } }
        }
        w.clubs[uid] = c
    }
}

// MARK: - Assistant suggestions based on the next opponent

struct AssistantAdvice {
    var headline: String
    var reasoning: String
    var summary: String
    var mentality: Mentality
    var style: PlayStyle?
    var pressing: Int?
    var line: Int?

    static func suggest(_ w: World) -> AssistantAdvice? {
        guard let f = w.nextUserFixture() else { return nil }
        let uid = w.userClubId
        let oppId = f.home == uid ? f.away : f.home
        let opp = w.club(oppId)
        let diff = w.teamRating(uid) - w.teamRating(oppId) + (f.home == uid ? 2 : -2)
        let t = opp.tactics
        let oppHighLine = t.defensiveLine >= 4 || t.highPress
        let oppLowBlock = t.lowBlock || t.defensiveLine <= 2
        var mentality: Mentality = diff >= 6 ? .attacking : (diff <= -6 ? .defensive : .balanced)
        var style: PlayStyle? = nil
        var why = "\(opp.name) are rated \(w.teamRating(oppId)) against our \(w.teamRating(uid))"
        if oppHighLine && diff < 8 { style = .counter; why += " and play a high line – there is space in behind for quick counter-attacks." }
        else if oppLowBlock && diff > -4 { style = .possession; mentality = diff >= 3 ? .attacking : .balanced; why += " and sit deep – be patient, keep the ball and pull them out of shape." }
        else if diff >= 8 { style = .highPress; why += ". We should dominate – press high and put them under pressure early." }
        else if diff <= -8 { style = .lowBlock; mentality = .defensive; why += ". They are clearly stronger – stay compact and hit them on the break." }
        else { why += ". An even contest – stay balanced and let the quality of our XI decide it." }
        let headline = style.map { "Suggested approach: \($0.rawValue)" } ?? "Suggested approach: stay balanced"
        return AssistantAdvice(headline: headline, reasoning: why, summary: "\(style?.rawValue ?? "Current style"), \(mentality.label.lowercased()) mentality", mentality: mentality, style: style, pressing: nil, line: nil)
    }

    static func apply(_ a: AssistantAdvice, _ w: inout World) {
        let uid = w.userClubId
        if let s = a.style { w.clubs[uid]!.tactics.applyStyle(s) }
        w.clubs[uid]!.tactics.mentality = a.mentality
    }
}
