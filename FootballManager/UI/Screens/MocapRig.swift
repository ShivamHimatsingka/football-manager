import Foundation
import simd

/// Reads a skeletal-animation glTF/GLB (e.g. the Mixamo "Xbot" with idle/walk/run clips), evaluates the clips
/// and retargets the motion onto the game's players as hip/knee/shoulder/elbow/torso angles.
/// Put the file at ~/Library/Application Support/FootballManager/Models/mocap.glb (tools/fetch_assets.py downloads one).
final class MocapRig {
    struct Pose {
        var thighL: Float = 0, shinL: Float = 0, thighR: Float = 0, shinR: Float = 0
        var armL: Float = 0, foreL: Float = 0, armR: Float = 0, foreR: Float = 0, lean: Float = 0, bob: Float = 0
        static func + (a: Pose, b: Pose) -> Pose {
            Pose(thighL: a.thighL + b.thighL, shinL: a.shinL + b.shinL, thighR: a.thighR + b.thighR, shinR: a.shinR + b.shinR, armL: a.armL + b.armL, foreL: a.foreL + b.foreL,
                 armR: a.armR + b.armR, foreR: a.foreR + b.foreR, lean: a.lean + b.lean, bob: a.bob + b.bob)
        }
        static func * (a: Pose, k: Float) -> Pose {
            Pose(thighL: a.thighL * k, shinL: a.shinL * k, thighR: a.thighR * k, shinR: a.shinR * k, armL: a.armL * k, foreL: a.foreL * k, armR: a.armR * k, foreR: a.foreR * k, lean: a.lean * k, bob: a.bob * k)
        }
    }
    struct Channel { let node: Int; let isRot: Bool; let times: [Float]; let vals: [SIMD4<Float>] }
    struct Clip { let duration: Float; let channels: [Channel] }

    static var url: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FootballManager/Models/mocap.glb") }
    static let shared: MocapRig? = MocapRig(url: MocapRig.url)

    private var parent: [Int] = [], order: [Int] = []
    private var restT: [SIMD3<Float>] = [], restR: [simd_quatf] = [], restS: [SIMD3<Float>] = []
    private var key: [String: Int] = [:]
    private(set) var clips: [String: Clip] = [:]
    private var restHipsY: Float = 1, thigh: Float = 0.4
    private let lock = NSLock()

    init?(url: URL) {
        guard let data = try? Data(contentsOf: url), data.count > 40 else { return nil }
        func u32(_ o: Int) -> Int { Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: o, as: UInt32.self) }) }
        guard u32(0) == 0x46546C67 else { return nil }                         // "glTF"
        let jsonLen = u32(12)
        guard let root = try? JSONSerialization.jsonObject(with: data.subdata(in: 20..<(20 + jsonLen))) as? [String: Any] else { return nil }
        let binStart = 20 + jsonLen + 8
        let accessors = root["accessors"] as? [[String: Any]] ?? [], views = root["bufferViews"] as? [[String: Any]] ?? []
        func read(_ ai: Int) -> [Float] {
            let a = accessors[ai]; guard let vi = a["bufferView"] as? Int, let n = a["count"] as? Int, let ty = a["type"] as? String else { return [] }
            let bv = views[vi]; let comps = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4][ty] ?? 1
            let off = binStart + (bv["byteOffset"] as? Int ?? 0) + (a["byteOffset"] as? Int ?? 0), stride = (bv["byteStride"] as? Int) ?? comps * 4
            var out = [Float](); out.reserveCapacity(n * comps)
            data.withUnsafeBytes { raw in for i in 0..<n { for c in 0..<comps { out.append(raw.loadUnaligned(fromByteOffset: off + i * stride + c * 4, as: Float.self)) } } }
            return out
        }
        let nodes = root["nodes"] as? [[String: Any]] ?? []
        guard !nodes.isEmpty else { return nil }
        parent = Array(repeating: -1, count: nodes.count)
        for (i, n) in nodes.enumerated() {
            let t = (n["translation"] as? [Double]) ?? [0, 0, 0], r = (n["rotation"] as? [Double]) ?? [0, 0, 0, 1], s = (n["scale"] as? [Double]) ?? [1, 1, 1]
            restT.append(SIMD3<Float>(Float(t[0]), Float(t[1]), Float(t[2]))); restS.append(SIMD3<Float>(Float(s[0]), Float(s[1]), Float(s[2])))
            restR.append(simd_quatf(ix: Float(r[0]), iy: Float(r[1]), iz: Float(r[2]), r: Float(r[3])))
            for c in (n["children"] as? [Int]) ?? [] { parent[c] = i }
            if let nm = n["name"] as? String { key[nm.replacingOccurrences(of: "mixamorig:", with: "").replacingOccurrences(of: "mixamorig", with: "")] = i }
        }
        var seen = Set<Int>()
        func visit(_ i: Int) { guard !seen.contains(i) else { return }; if parent[i] >= 0 { visit(parent[i]) }; seen.insert(i); order.append(i) }
        for i in 0..<nodes.count { visit(i) }
        for need in ["Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand", "Neck"] where key[need] == nil { return nil }
        for a in (root["animations"] as? [[String: Any]]) ?? [] {
            guard let name = a["name"] as? String, let chs = a["channels"] as? [[String: Any]], let samplers = a["samplers"] as? [[String: Any]] else { continue }
            var channels: [Channel] = []; var dur: Float = 0
            for ch in chs {
                guard let si = ch["sampler"] as? Int, let tg = ch["target"] as? [String: Any], let ni = tg["node"] as? Int, let path = tg["path"] as? String, path == "rotation" || path == "translation" else { continue }
                let times = read(samplers[si]["input"] as! Int), raw = read(samplers[si]["output"] as! Int)
                let comps = path == "rotation" ? 4 : 3
                guard times.count > 0, raw.count >= times.count * comps else { continue }
                var vals: [SIMD4<Float>] = []
                for i in 0..<times.count { vals.append(SIMD4<Float>(raw[i * comps], raw[i * comps + 1], raw[i * comps + 2], comps == 4 ? raw[i * comps + 3] : 0)) }
                dur = max(dur, times.last ?? 0); channels.append(Channel(node: ni, isRot: path == "rotation", times: times, vals: vals))
            }
            clips[name.lowercased()] = Clip(duration: max(dur, 0.01), channels: channels)
        }
        guard clips["run"] != nil, clips["walk"] != nil, clips["idle"] != nil else { return nil }
        let w = worldMatrices(clip: nil, t: 0)
        func pos(_ k: String) -> SIMD3<Float> { let c = w[key[k]!].columns.3; return SIMD3<Float>(c.x, c.y, c.z) }
        restHipsY = pos("Hips").y; thigh = max(0.01, simd_length(pos("LeftUpLeg") - pos("LeftLeg")))
    }

    private func worldMatrices(clip: Clip?, t: Float) -> [simd_float4x4] {
        var lt = restT, lr = restR
        if let c = clip {
            let tt = c.duration > 0 ? t.truncatingRemainder(dividingBy: c.duration) : 0
            for ch in c.channels {
                var lo = 0, hi = ch.times.count - 1
                while hi - lo > 1 { let mid = (lo + hi) / 2; if ch.times[mid] <= tt { lo = mid } else { hi = mid } }
                let t0 = ch.times[lo], t1 = ch.times[min(hi, ch.times.count - 1)]
                let f = t1 > t0 ? min(1, max(0, (tt - t0) / (t1 - t0))) : 0
                let a = ch.vals[lo], b = ch.vals[min(hi, ch.vals.count - 1)]
                if ch.isRot { lr[ch.node] = simd_slerp(simd_quatf(ix: a.x, iy: a.y, iz: a.z, r: a.w), simd_quatf(ix: b.x, iy: b.y, iz: b.z, r: b.w), f) }
                else { lt[ch.node] = SIMD3<Float>(a.x, a.y, a.z) * (1 - f) + SIMD3<Float>(b.x, b.y, b.z) * f }
            }
        }
        var world = [simd_float4x4](repeating: matrix_identity_float4x4, count: restT.count)
        for n in order {
            var m = simd_float4x4(lr[n])
            m.columns.0 *= restS[n].x; m.columns.1 *= restS[n].y; m.columns.2 *= restS[n].z
            m.columns.3 = SIMD4<Float>(lt[n].x, lt[n].y, lt[n].z, 1)
            world[n] = parent[n] >= 0 ? world[parent[n]] * m : m
        }
        return world
    }

    func pose(_ clipName: String, _ t: Float) -> Pose {
        lock.lock(); defer { lock.unlock() }
        guard let clip = clips[clipName] else { return Pose() }
        let w = worldMatrices(clip: clip, t: t)
        func p(_ k: String) -> SIMD3<Float> { let c = w[key[k]!].columns.3; return SIMD3<Float>(c.x, c.y, c.z) }
        let up = SIMD3<Float>(0, 1, 0)
        let lateral = simd_normalize(p("LeftUpLeg") - p("RightUpLeg"))
        let fwd = simd_normalize(simd_cross(lateral, up))
        func swing(_ v: SIMD3<Float>) -> Float { atan2(simd_dot(v, fwd), -simd_dot(v, up)) }
        let tl = swing(p("LeftLeg") - p("LeftUpLeg")), sl = swing(p("LeftFoot") - p("LeftLeg"))
        let tr = swing(p("RightLeg") - p("RightUpLeg")), sr = swing(p("RightFoot") - p("RightLeg"))
        let al = swing(p("LeftForeArm") - p("LeftArm")), fl = swing(p("LeftHand") - p("LeftForeArm"))
        let ar = swing(p("RightForeArm") - p("RightArm")), fr = swing(p("RightHand") - p("RightForeArm"))
        let spine = p("Neck") - p("Hips")
        let lean = atan2(simd_dot(spine, fwd), simd_dot(spine, up))
        return Pose(thighL: tl, shinL: sl, thighR: tr, shinR: sr, armL: al, foreL: fl, armR: ar, foreR: fr, lean: lean, bob: (p("Hips").y - restHipsY) / thigh * 0.44)
    }
}
