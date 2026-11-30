import Foundation
import SceneKit
import AppKit
import simd

/// Loads a skinned humanoid from a glTF/GLB (e.g. the open Ready Player Me sample avatar) and renders it with SceneKit skinning.
/// File: ~/Library/Application Support/FootballManager/Models/avatar.glb  (tools/fetch_assets.py downloads one).
final class AvatarKit {
    struct Mat { var name: String; var color: NSColor; var tex: NSImage?; var normal: NSImage?; var rough: CGFloat; var metal: CGFloat; var alpha: String; var double: Bool }
    struct Prim { var role = "avatar"; var pf: [Float] = []; var idx: [UInt32] = []; var pos: SCNGeometrySource; var nor: SCNGeometrySource?; var uv: SCNGeometrySource?; var el: SCNGeometryElement; var w: SCNGeometrySource; var j: SCNGeometrySource; var mat: Int; var node: Int; var skin: Int }

    static var url: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FootballManager/Models/avatar.glb") }
    static let shared: AvatarKit? = AvatarKit(url: AvatarKit.url)

    var names: [String] = [], parent: [Int] = [], order: [Int] = []
    var restT: [simd_float3] = [], restR: [simd_quatf] = [], restS: [simd_float3] = [], restWorld: [simd_quatf] = []
    var prims: [Prim] = [], mats: [Mat] = []
    var joints: [Int] = [], ibms: [NSValue] = []
    var minY: Float = 0, maxY: Float = 1.8
    var index: [String: Int] = [:]
    var restPos: [simd_float3] = []

    init?(url: URL) {
        guard let data = try? Data(contentsOf: url), data.count > 100 else { return nil }
        func u32(_ o: Int) -> Int { Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: o, as: UInt32.self) }) }
        guard u32(0) == 0x46546C67 else { return nil }
        let jl = u32(12)
        guard let root = try? JSONSerialization.jsonObject(with: data.subdata(in: 20..<(20 + jl))) as? [String: Any] else { return nil }
        let bin = 20 + jl + 8
        let accs = root["accessors"] as? [[String: Any]] ?? [], views = root["bufferViews"] as? [[String: Any]] ?? []
        func raw(_ ai: Int) -> (off: Int, n: Int, comps: Int, ct: Int, stride: Int, norm: Bool) {
            let a = accs[ai]; let bv = views[a["bufferView"] as? Int ?? 0]
            let ty = a["type"] as? String ?? "SCALAR"; let comps = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16][ty] ?? 1
            let ct = a["componentType"] as? Int ?? 5126; let bytes = (ct == 5126 || ct == 5125) ? 4 : ((ct == 5123 || ct == 5122) ? 2 : 1)
            return (bin + (bv["byteOffset"] as? Int ?? 0) + (a["byteOffset"] as? Int ?? 0), a["count"] as? Int ?? 0, comps, ct, (bv["byteStride"] as? Int) ?? comps * bytes, a["normalized"] as? Bool ?? false)
        }
        func floats(_ ai: Int) -> [Float] {
            let r = raw(ai); var out = [Float](); out.reserveCapacity(r.n * r.comps)
            data.withUnsafeBytes { p in for i in 0..<r.n { for c in 0..<r.comps { out.append(p.loadUnaligned(fromByteOffset: r.off + i * r.stride + c * 4, as: Float.self)) } } }
            return out
        }
        func ints(_ ai: Int) -> [UInt32] {
            let r = raw(ai); var out = [UInt32](); out.reserveCapacity(r.n * r.comps)
            data.withUnsafeBytes { p in for i in 0..<r.n { for c in 0..<r.comps {
                let o = r.off + i * r.stride + c * (r.ct == 5125 ? 4 : (r.ct == 5123 ? 2 : 1))
                out.append(r.ct == 5125 ? p.loadUnaligned(fromByteOffset: o, as: UInt32.self) : (r.ct == 5123 ? UInt32(p.loadUnaligned(fromByteOffset: o, as: UInt16.self)) : UInt32(p.loadUnaligned(fromByteOffset: o, as: UInt8.self)))) } } }
            return out
        }
        // nodes
        let nodes = root["nodes"] as? [[String: Any]] ?? []
        parent = Array(repeating: -1, count: nodes.count)
        for (i, n) in nodes.enumerated() {
            let t = (n["translation"] as? [Double]) ?? [0, 0, 0], r = (n["rotation"] as? [Double]) ?? [0, 0, 0, 1], s = (n["scale"] as? [Double]) ?? [1, 1, 1]
            restT.append(simd_float3(Float(t[0]), Float(t[1]), Float(t[2]))); restS.append(simd_float3(Float(s[0]), Float(s[1]), Float(s[2])))
            restR.append(simd_quatf(ix: Float(r[0]), iy: Float(r[1]), iz: Float(r[2]), r: Float(r[3])))
            names.append(n["name"] as? String ?? "node\(i)"); index[names[i]] = i
            for c in (n["children"] as? [Int]) ?? [] { parent[c] = i }
        }
        var seen = Set<Int>()
        func visit(_ i: Int) { guard !seen.contains(i) else { return }; if parent[i] >= 0 { visit(parent[i]) }; seen.insert(i); order.append(i) }
        for i in 0..<nodes.count { visit(i) }
        restWorld = Array(repeating: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), count: nodes.count)
        for i in order { restWorld[i] = parent[i] >= 0 ? restWorld[parent[i]] * restR[i] : restR[i] }
        // skin
        guard let skins = root["skins"] as? [[String: Any]], let skin = skins.first, let js = skin["joints"] as? [Int] else { return nil }
        joints = js
        if let ia = skin["inverseBindMatrices"] as? Int { let f = floats(ia); for k in 0..<js.count { let m = Array(f[(k * 16)..<(k * 16 + 16)]); ibms.append(NSValue(scnMatrix4: SCNMatrix4(m11: CGFloat(m[0]), m12: CGFloat(m[1]), m13: CGFloat(m[2]), m14: CGFloat(m[3]), m21: CGFloat(m[4]), m22: CGFloat(m[5]), m23: CGFloat(m[6]), m24: CGFloat(m[7]), m31: CGFloat(m[8]), m32: CGFloat(m[9]), m33: CGFloat(m[10]), m34: CGFloat(m[11]), m41: CGFloat(m[12]), m42: CGFloat(m[13]), m43: CGFloat(m[14]), m44: CGFloat(m[15])))) } }
        guard ibms.count == js.count else { return nil }
        // images & materials
        let images = root["images"] as? [[String: Any]] ?? [], textures = root["textures"] as? [[String: Any]] ?? []
        var imgCache: [Int: NSImage] = [:]
        func image(forTexture ti: Int?) -> NSImage? {
            guard let ti = ti, ti < textures.count, let src = textures[ti]["source"] as? Int, src < images.count else { return nil }
            if let c = imgCache[src] { return c }
            guard let bvi = images[src]["bufferView"] as? Int else { return nil }
            let bv = views[bvi]; let o = bin + (bv["byteOffset"] as? Int ?? 0), l = bv["byteLength"] as? Int ?? 0
            let img = NSImage(data: data.subdata(in: o..<(o + l))); if let i = img { imgCache[src] = i }; return img
        }
        for m in (root["materials"] as? [[String: Any]]) ?? [] {
            let pbr = m["pbrMetallicRoughness"] as? [String: Any] ?? [:]
            let bc = pbr["baseColorFactor"] as? [Double] ?? [1, 1, 1, 1]
            mats.append(Mat(name: m["name"] as? String ?? "", color: NSColor(calibratedRed: bc[0], green: bc[1], blue: bc[2], alpha: bc[3]),
                            tex: image(forTexture: (pbr["baseColorTexture"] as? [String: Any])?["index"] as? Int), normal: image(forTexture: (m["normalTexture"] as? [String: Any])?["index"] as? Int),
                            rough: CGFloat(pbr["roughnessFactor"] as? Double ?? 0.7), metal: CGFloat(pbr["metallicFactor"] as? Double ?? 0), alpha: m["alphaMode"] as? String ?? "OPAQUE", double: m["doubleSided"] as? Bool ?? false))
        }
        // meshes on skinned nodes
        let meshes = root["meshes"] as? [[String: Any]] ?? []
        var lo: Float = .greatestFiniteMagnitude, hi: Float = -.greatestFiniteMagnitude
        for (ni, n) in nodes.enumerated() {
            guard let mi = n["mesh"] as? Int, n["skin"] != nil, mi < meshes.count else { continue }
            for pr in (meshes[mi]["primitives"] as? [[String: Any]]) ?? [] {
                guard let at = pr["attributes"] as? [String: Int], let pa = at["POSITION"], let ja = at["JOINTS_0"], let wa = at["WEIGHTS_0"], let ia = pr["indices"] as? Int else { continue }
                let pf = floats(pa); let nv = pf.count / 3
                var verts = [SCNVector3](); verts.reserveCapacity(nv)
                for i in 0..<nv { verts.append(SCNVector3(CGFloat(pf[i * 3]), CGFloat(pf[i * 3 + 1]), CGFloat(pf[i * 3 + 2]))); lo = min(lo, pf[i * 3 + 1]); hi = max(hi, pf[i * 3 + 1]) }
                var nor: SCNGeometrySource? = nil, uv: SCNGeometrySource? = nil
                if let na = at["NORMAL"] { let nf = floats(na); nor = SCNGeometrySource(normals: (0..<nv).map { SCNVector3(CGFloat(nf[$0 * 3]), CGFloat(nf[$0 * 3 + 1]), CGFloat(nf[$0 * 3 + 2])) }) }
                if let ua = at["TEXCOORD_0"] { let uf = floats(ua); uv = SCNGeometrySource(textureCoordinates: (0..<nv).map { CGPoint(x: CGFloat(uf[$0 * 2]), y: CGFloat(uf[$0 * 2 + 1])) }) }
                let jr = ints(ja); var jd = Data(); for v in jr { var x = UInt16(v); jd.append(Data(bytes: &x, count: 2)) }
                let wr = raw(wa); var wf = [Float]()
                if wr.ct == 5126 { wf = floats(wa) } else { let wi = ints(wa); let d: Float = wr.ct == 5123 ? 65535 : 255; wf = wi.map { Float($0) / d } }
                let wd = wf.withUnsafeBufferPointer { Data(buffer: $0) }
                let idx = ints(ia); let ed = idx.withUnsafeBufferPointer { Data(buffer: $0) }
                let el = SCNGeometryElement(data: ed, primitiveType: .triangles, primitiveCount: idx.count / 3, bytesPerIndex: 4)
                let wsrc = SCNGeometrySource(data: wd, semantic: .boneWeights, vectorCount: nv, usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
                let jsrc = SCNGeometrySource(data: jd, semantic: .boneIndices, vectorCount: nv, usesFloatComponents: false, componentsPerVector: 4, bytesPerComponent: 2, dataOffset: 0, dataStride: 8)
                prims.append(Prim(pf: pf, idx: idx, pos: SCNGeometrySource(vertices: verts), nor: nor, uv: uv, el: el, w: wsrc, j: jsrc, mat: pr["material"] as? Int ?? 0, node: ni, skin: 0))
            }
        }
        guard !prims.isEmpty, index["Hips"] != nil, index["LeftUpLeg"] != nil else { return nil }
        minY = lo; maxY = hi
        // rest-pose joint positions
        var wm = [simd_float4x4](repeating: matrix_identity_float4x4, count: nodes.count)
        for i in order {
            var m = simd_float4x4(restR[i]); m.columns.0 *= restS[i].x; m.columns.1 *= restS[i].y; m.columns.2 *= restS[i].z; m.columns.3 = simd_float4(restT[i].x, restT[i].y, restT[i].z, 1)
            wm[i] = parent[i] >= 0 ? wm[parent[i]] * m : m
        }
        restPos = wm.map { simd_float3($0.columns.3.x, $0.columns.3.y, $0.columns.3.z) }
        // drop the sample's suit and shoes: we tailor our own football kit below
        prims.removeAll { p in let n = mats.indices.contains(p.mat) ? mats[p.mat].name.lowercased() : ""; return n.contains("top") || n.contains("bottom") || n.contains("footwear") }
        buildKit(lo: lo, hi: hi)
    }

    // MARK: procedurally tailored football kit, skinned to the avatar's bones
    private func P(_ n: String) -> simd_float3 { restPos[index[n] ?? 0] }
    private func jointIdx(_ n: String) -> Int { joints.firstIndex(of: index[n] ?? -1) ?? 0 }

    private func tube(role: String, from a: simd_float3, to b: simd_float3, rings: Int, radii: (Float) -> (Float, Float), ref: simd_float3 = simd_float3(1, 0, 0), weights: (Float) -> [(String, Float)], uv: (simd_float3) -> CGPoint) {
        let axis = simd_normalize(b - a)
        var u = simd_cross(axis, ref); if simd_length(u) < 0.2 { u = simd_cross(axis, simd_float3(0, 0, 1)) }
        u = simd_normalize(u); let v = simd_normalize(simd_cross(axis, u))
        let m = 28
        var verts = [SCNVector3](), nors = [SCNVector3](), uvs = [CGPoint](), wArr = [Float](), jData = Data(), idx = [UInt32]()
        for r in 0..<rings {
            let t = Float(r) / Float(rings - 1); let (rx, rz) = radii(t); let c = a + (b - a) * t
            var ws = weights(t).sorted { $0.1 > $1.1 }; if ws.count > 4 { ws = Array(ws.prefix(4)) }
            let tot = max(0.0001, ws.reduce(0) { $0 + $1.1 })
            for k in 0..<m {
                let th = Float(k) / Float(m) * 2 * .pi
                let p = c + u * (rx * cos(th)) + v * (rz * sin(th))
                let nn = simd_normalize(u * (cos(th) / max(rx, 0.001)) + v * (sin(th) / max(rz, 0.001)))
                verts.append(SCNVector3(CGFloat(p.x), CGFloat(p.y), CGFloat(p.z))); nors.append(SCNVector3(CGFloat(nn.x), CGFloat(nn.y), CGFloat(nn.z))); uvs.append(uv(p))
                for q in 0..<4 {
                    let (nm, w) = q < ws.count ? ws[q] : (ws[0].0, 0)
                    var ji = UInt16(jointIdx(nm)); jData.append(Data(bytes: &ji, count: 2)); wArr.append(q < ws.count ? w / tot : 0)
                }
            }
        }
        for r in 0..<(rings - 1) { for k in 0..<m {
            let a0 = UInt32(r * m + k), a1 = UInt32(r * m + (k + 1) % m), b0 = UInt32((r + 1) * m + k), b1 = UInt32((r + 1) * m + (k + 1) % m)
            idx += [a0, b0, a1, a1, b0, b1]
        } }
        let ed = idx.withUnsafeBufferPointer { Data(buffer: $0) }
        let el = SCNGeometryElement(data: ed, primitiveType: .triangles, primitiveCount: idx.count / 3, bytesPerIndex: 4)
        let wd = wArr.withUnsafeBufferPointer { Data(buffer: $0) }
        prims.append(Prim(role: role, pf: [], idx: [], pos: SCNGeometrySource(vertices: verts), nor: SCNGeometrySource(normals: nors), uv: SCNGeometrySource(textureCoordinates: uvs), el: el,
                          w: SCNGeometrySource(data: wd, semantic: .boneWeights, vectorCount: verts.count, usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16),
                          j: SCNGeometrySource(data: jData, semantic: .boneIndices, vectorCount: verts.count, usesFloatComponents: false, componentsPerVector: 4, bytesPerComponent: 2, dataOffset: 0, dataStride: 8), mat: -1, node: 0, skin: 0))
    }

    private func buildKit(lo: Float, hi: Float) {
        let H = hi - lo
        func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
        func blend(_ names: [String], _ t: Float) -> [(String, Float)] {     // smooth weights along a chain of bones
            let f = t * Float(names.count - 1); let i = min(names.count - 2, Int(f)); let w = f - Float(i)
            return [(names[i], 1 - w), (names[i + 1], w)]
        }
        let jerseyUV: (simd_float3) -> CGPoint = { p in CGPoint(x: CGFloat(0.5 + p.x / 0.40), y: CGFloat((p.y - (self.P("Hips").y - 0.05)) / 0.5)) }
        let flat: (simd_float3) -> CGPoint = { _ in CGPoint(x: 0.5, y: 0.5) }
        let hips = P("Hips"), neck = P("Neck"), spine2 = P("Spine2")
        // jersey body
        tube(role: "jersey", from: hips + simd_float3(0, -0.06, 0), to: simd_float3(spine2.x, neck.y - 0.045, spine2.z), rings: 12,
             radii: { t in (lerp(0.158, 0.186, sin(t * .pi * 0.9)), lerp(0.094, 0.108, sin(t * .pi * 0.9))) }, ref: simd_float3(1, 0, 0),
             weights: { t in blend(["Hips", "Spine", "Spine1", "Spine2"], t) }, uv: jerseyUV)
        for side in ["Left", "Right"] {
            let sh = P(side + "Arm"), el = P(side + "ForeArm"); let dir = simd_normalize(el - sh)
            tube(role: "sleeve", from: sh - dir * 0.04, to: sh + (el - sh) * 0.46, rings: 6, radii: { t in (lerp(0.07, 0.058, t), lerp(0.07, 0.058, t)) }, ref: simd_float3(0, 1, 0),
                 weights: { t in t < 0.25 ? [(side + "Arm", 0.7), ("Spine2", 0.3)] : [(side + "Arm", 1)] }, uv: { _ in CGPoint(x: 0.03, y: 0.5) })
            // shorts leg, bare thigh, sock, boot
            let up = P(side + "UpLeg"), kn = P(side + "Leg"), ft = P(side + "Foot")
            tube(role: "shorts", from: up + simd_float3(0, 0.04, 0), to: up + (kn - up) * 0.52, rings: 5, radii: { t in (lerp(0.1, 0.092, t), lerp(0.1, 0.092, t)) }, ref: simd_float3(1, 0, 0),
                 weights: { t in t < 0.2 ? [(side + "UpLeg", 0.6), ("Hips", 0.4)] : [(side + "UpLeg", 1)] }, uv: flat)
            tube(role: "skin", from: up + (kn - up) * 0.5, to: kn + (ft - kn) * 0.04, rings: 5, radii: { t in (lerp(0.088, 0.062, t), lerp(0.088, 0.062, t)) }, ref: simd_float3(1, 0, 0),
                 weights: { t in t > 0.85 ? [(side + "UpLeg", 0.4), (side + "Leg", 0.6)] : [(side + "UpLeg", 1)] }, uv: flat)
            tube(role: "socks", from: kn - (kn - ft) * 0.0, to: ft + simd_float3(0, 0.035, 0), rings: 7, radii: { t in (lerp(0.066, 0.045, t) + 0.008 * sin(t * .pi), lerp(0.068, 0.047, t) + 0.008 * sin(t * .pi)) }, ref: simd_float3(1, 0, 0),
                 weights: { t in t > 0.8 ? [(side + "Leg", 0.5), (side + "Foot", 0.5)] : [(side + "Leg", 1)] }, uv: flat)
            let heel = simd_float3(ft.x, lo + 0.045, ft.z - 0.07), toe = simd_float3(ft.x, lo + 0.035, ft.z + 0.2)
            tube(role: "boots", from: heel, to: toe, rings: 7, radii: { t in (lerp(0.048, 0.042, t) * (t > 0.85 ? 0.7 : 1), lerp(0.05, 0.034, t) * (t > 0.9 ? 0.6 : 1)) }, ref: simd_float3(0, 1, 0),
                 weights: { _ in [(side + "Foot", 1)] }, uv: flat)
        }
        // collar and sleeve cuffs in the secondary colour
        tube(role: "collar", from: simd_float3(spine2.x, neck.y - 0.07, spine2.z), to: simd_float3(spine2.x, neck.y - 0.03, spine2.z), rings: 3, radii: { t in (lerp(0.092, 0.07, t), lerp(0.085, 0.066, t)) }, ref: simd_float3(1, 0, 0),
             weights: { t in [("Spine2", 1 - t), ("Neck", t)] }, uv: flat)
        for side in ["Left", "Right"] {
            let sh = P(side + "Arm"), el = P(side + "ForeArm")
            tube(role: "collar", from: sh + (el - sh) * 0.40, to: sh + (el - sh) * 0.47, rings: 3, radii: { _ in (0.064, 0.064) }, ref: simd_float3(0, 1, 0), weights: { _ in [(side + "Arm", 1)] }, uv: flat)
        }
        // pelvis band of the shorts
        tube(role: "shorts", from: hips + simd_float3(0, -0.02, 0), to: hips + simd_float3(0, -0.2, 0), rings: 5, radii: { t in (lerp(0.160, 0.168, t), lerp(0.100, 0.108, t)) }, ref: simd_float3(1, 0, 0),
             weights: { _ in [("Hips", 1)] }, uv: flat)
    }

    static let skinTints: [NSColor] = [NSColor(calibratedRed: 1, green: 1, blue: 1, alpha: 1), NSColor(calibratedRed: 0.97, green: 0.88, blue: 0.80, alpha: 1), NSColor(calibratedRed: 0.86, green: 0.70, blue: 0.56, alpha: 1),
                                       NSColor(calibratedRed: 0.68, green: 0.48, blue: 0.34, alpha: 1), NSColor(calibratedRed: 0.5, green: 0.34, blue: 0.23, alpha: 1), NSColor(calibratedRed: 0.36, green: 0.24, blue: 0.17, alpha: 1)]

    func instantiate(kitA: NSColor, kitB: NSColor, skin: Int, hair: NSColor, beard: Int, bald: Bool, boot: NSColor, height: CGFloat, shirtTex: NSImage? = nil, skinColor: NSColor? = nil, number: Int = 0, surname: String = "", numColor: NSColor = .white, hairStyle: Int = 1, bodyW: CGFloat = 1, headScale: SIMD3<Float> = SIMD3<Float>(1, 1, 1), sockColor: NSColor? = nil, skinGarment: NSColor? = nil) -> Instance {
        let root = SCNNode()
        var sn: [SCNNode] = []
        for i in 0..<names.count { let n = SCNNode(); n.name = names[i]; n.simdPosition = restT[i]; n.simdOrientation = restR[i]; n.simdScale = restS[i]; sn.append(n) }
        for i in 0..<names.count { if parent[i] >= 0 { sn[parent[i]].addChildNode(sn[i]) } else { root.addChildNode(sn[i]) } }
        let bones = joints.map { sn[$0] }
        let skeleton = sn[parent[joints[0]] >= 0 ? parent[joints[0]] : joints[0]]
        var matCache: [Int: SCNMaterial] = [:]
        func material(_ mi: Int) -> SCNMaterial {
            if let m = matCache[mi] { return m }
            let d = mats.indices.contains(mi) ? mats[mi] : Mat(name: "", color: .white, tex: nil, normal: nil, rough: 0.7, metal: 0, alpha: "OPAQUE", double: false)
            let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.name = d.name
            let nm = d.name.lowercased()
            if nm.contains("top") || nm.contains("outfit_top") { m.diffuse.contents = kitA; m.roughness.contents = 0.75 }
            else if nm.contains("bottom") { m.diffuse.contents = kitB; m.roughness.contents = 0.75 }
            else if nm.contains("footwear") { m.diffuse.contents = boot; m.roughness.contents = 0.4 }
            else {
                m.diffuse.contents = d.tex ?? d.color; m.roughness.contents = d.rough; m.metalness.contents = d.metal
                if nm.contains("skin") || nm.contains("body") { m.multiply.contents = Self.skinTints[max(0, min(5, skin))] }
                if nm.contains("headwear") || nm.contains("hair") { m.multiply.contents = hair; m.diffuse.contents = d.tex ?? NSColor.white }
                if nm.contains("beard") { m.multiply.contents = hair }
            }
            if let n = d.normal, !(nm.contains("top") || nm.contains("bottom")) || true { m.normal.contents = n }
            if d.alpha != "OPAQUE" { m.transparencyMode = .aOne; m.isDoubleSided = true; m.writesToDepthBuffer = true }
            m.isDoubleSided = d.double || d.alpha != "OPAQUE"
            matCache[mi] = m; return m
        }
        func roleMaterial(_ role: String) -> SCNMaterial {
            let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.isDoubleSided = true
            switch role {
            case "jersey": if let t = shirtTex { m.diffuse.contents = t; m.diffuse.wrapS = .repeat; m.diffuse.wrapT = .repeat } else { m.diffuse.contents = kitA }; m.roughness.contents = 0.8
            case "shorts": m.diffuse.contents = kitB; m.roughness.contents = 0.8
            case "collar": m.diffuse.contents = kitB; m.roughness.contents = 0.7
            case "sleeve": m.diffuse.contents = kitA; m.roughness.contents = 0.8
            case "socks": m.diffuse.contents = sockColor ?? kitA; m.roughness.contents = 0.85
            case "boots": m.diffuse.contents = boot; m.roughness.contents = 0.35; m.metalness.contents = 0.1
            default: m.diffuse.contents = skinGarment ?? skinColor ?? NSColor(calibratedRed: 0.85, green: 0.68, blue: 0.55, alpha: 1); m.roughness.contents = 0.6
            }
            return m
        }
        var roleMats: [String: SCNMaterial] = [:]
        for pr in prims {
            if pr.role != "avatar" {
                let rm = roleMats[pr.role] ?? roleMaterial(pr.role); roleMats[pr.role] = rm
                var srcs = [pr.pos]; if let n = pr.nor { srcs.append(n) }; if let u = pr.uv { srcs.append(u) }
                let geo = SCNGeometry(sources: srcs, elements: [pr.el]); geo.materials = [rm]
                let skinner = SCNSkinner(baseGeometry: geo, bones: bones, boneInverseBindTransforms: ibms, boneWeights: pr.w, boneIndices: pr.j); skinner.skeleton = skeleton
                let mesh = SCNNode(geometry: geo); mesh.skinner = skinner; sn[0].parent == nil ? root.addChildNode(mesh) : root.addChildNode(mesh); continue
            }
            let mname = mats.indices.contains(pr.mat) ? mats[pr.mat].name.lowercased() : ""
            if mname.contains("beard") && beard == 0 { continue }
            if mname.contains("headwear") || mname.contains("hair") { continue }      // the sample's hat is replaced by procedural hair below
            var srcs = [pr.pos]; if let n = pr.nor { srcs.append(n) }; if let u = pr.uv { srcs.append(u) }
            let geo = SCNGeometry(sources: srcs, elements: [pr.el]); geo.materials = [material(pr.mat)]
            let skinner = SCNSkinner(baseGeometry: geo, bones: bones, boneInverseBindTransforms: ibms, boneWeights: pr.w, boneIndices: pr.j)
            skinner.skeleton = skeleton
            let holder = sn[pr.node]; let mesh = SCNNode(geometry: geo); mesh.skinner = skinner; mesh.name = "mesh\(pr.node)"
            holder.addChildNode(mesh)
        }
        if let hi = index["Head"] {
            sn[hi].scale = SCNVector3(CGFloat(headScale.x), CGFloat(headScale.y), CGFloat(headScale.z))
            if !bald && hairStyle != 0 {
                let hm = SCNMaterial(); hm.lightingModel = .physicallyBased; hm.diffuse.contents = hair; hm.roughness.contents = 0.85
                func ball(_ r: CGFloat, _ pos: SCNVector3, _ sc: SCNVector3) { let g = SCNSphere(radius: r); g.segmentCount = 28; g.firstMaterial = hm; let n = SCNNode(geometry: g); n.position = pos; n.scale = sc; sn[hi].addChildNode(n) }
                switch hairStyle {
                case 2: ball(0.108, SCNVector3(0, 0.128, -0.01), SCNVector3(0.95, 0.62, 1.03))                            // buzz cut
                case 3: for k in 0..<9 { let a = Double(k) / 9 * 2 * .pi; ball(0.05, SCNVector3(CGFloat(cos(a)) * 0.075, 0.18 + CGFloat(k % 2) * 0.012, CGFloat(sin(a)) * 0.07 - 0.01), SCNVector3(1, 1, 1)) }; ball(0.07, SCNVector3(0, 0.2, -0.01), SCNVector3(1, 0.8, 1))   // curls
                case 4: ball(0.165, SCNVector3(0, 0.15, -0.02), SCNVector3(1.0, 0.92, 1.0))                                   // afro
                case 5: ball(0.114, SCNVector3(0, 0.13, -0.015), SCNVector3(0.97, 0.78, 1.06)); let tail = SCNCapsule(capRadius: 0.05, height: 0.3); tail.firstMaterial = hm; let tn = SCNNode(geometry: tail); tn.position = SCNVector3(0, 0.0, -0.1); sn[hi].addChildNode(tn)   // long hair
                case 6: ball(0.112, SCNVector3(0, 0.13, -0.012), SCNVector3(0.95, 0.74, 1.04)); ball(0.05, SCNVector3(0, 0.2, -0.07), SCNVector3(1, 1, 1))      // bun
                case 7: ball(0.112, SCNVector3(0, 0.13, -0.012), SCNVector3(0.95, 0.74, 1.04)); ball(0.06, SCNVector3(0.02, 0.19, 0.05), SCNVector3(1.2, 0.55, 0.9))   // slicked quiff
                default: ball(0.112, SCNVector3(0, 0.13, -0.012), SCNVector3(0.95, 0.74, 1.04))                           // short
                }
            }
        }
        if number > 0 {
            let chestY = CGFloat(P("Spine1").y)
            let num = SCNPlane(width: 0.26, height: 0.26); let nm = SCNMaterial(); nm.diffuse.contents = MatchPitch3D.numberImage(number, color: numColor); nm.transparencyMode = .aOne; nm.lightingModel = .constant; num.firstMaterial = nm
            let nn = SCNNode(geometry: num); nn.position = SCNVector3(0, chestY - 0.02, -0.122); nn.eulerAngles.y = .pi; root.addChildNode(nn)
            let nameP = SCNPlane(width: 0.34, height: 0.07); let nmm = SCNMaterial(); nmm.diffuse.contents = MatchPitch3D.nameImage(surname.uppercased(), color: numColor); nmm.transparencyMode = .aOne; nmm.lightingModel = .constant; nameP.firstMaterial = nmm
            let nnn = SCNNode(geometry: nameP); nnn.position = SCNVector3(0, chestY + 0.17, -0.118); nnn.eulerAngles.y = .pi; root.addChildNode(nnn)
        }
        let k = CGFloat(1.8) * height / CGFloat(max(0.5, maxY - minY))
        root.scale = SCNVector3(k * bodyW, k, k * bodyW); root.position.y = CGFloat(-minY) * k
        let wrap = SCNNode(); wrap.addChildNode(root)
        return Instance(kit: self, wrap: wrap, nodes: sn)
    }

    final class Instance {
        let kit: AvatarKit; let wrap: SCNNode; let nodes: [SCNNode]
        init(kit: AvatarKit, wrap: SCNNode, nodes: [SCNNode]) { self.kit = kit; self.wrap = wrap; self.nodes = nodes }
        /// Angles are swings from "hanging straight down", positive = forward. Pose bones in a rotation-axis-independent way (world deltas).
        func apply(thighL: Float, shinL: Float, thighR: Float, shinR: Float, armL: Float, foreL: Float, armR: Float, foreR: Float) {
            func rx(_ a: Float) -> simd_quatf { simd_quatf(angle: -a, axis: simd_float3(1, 0, 0)) }
            func rz(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: simd_float3(0, 0, 1)) }
            let roll: Float = 1.36
            var delta: [String: simd_quatf] = [:]
            delta["LeftUpLeg"] = rx(thighL); delta["LeftLeg"] = rx(shinL)
            delta["RightUpLeg"] = rx(thighR); delta["RightLeg"] = rx(shinR)
            delta["LeftArm"] = rx(armL) * rz(-roll); delta["LeftForeArm"] = rx(foreL) * rz(-roll); delta["LeftHand"] = rx(foreL) * rz(-roll)
            delta["RightArm"] = rx(armR) * rz(roll); delta["RightForeArm"] = rx(foreR) * rz(roll); delta["RightHand"] = rx(foreR) * rz(roll)
            var cur = [simd_quatf](repeating: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), count: nodes.count)
            for i in kit.order {
                let pw = kit.parent[i] >= 0 ? cur[kit.parent[i]] : simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
                if let d = delta[kit.names[i]] {
                    let desired = d * kit.restWorld[i]
                    let local = simd_normalize(pw.inverse * desired)
                    nodes[i].simdOrientation = local; cur[i] = desired
                } else { cur[i] = pw * kit.restR[i] }
            }
        }
    }
}
