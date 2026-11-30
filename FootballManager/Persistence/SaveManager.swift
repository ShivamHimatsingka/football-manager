import Foundation

/// Adds defaults for fields introduced after a save was written, so older careers keep loading.
enum Migration {
    static func patch(_ root: inout [String: Any]) {
        func ensure(_ d: inout [String: Any], _ k: String, _ v: Any) { if d[k] == nil { d[k] = v } }
        ensure(&root, "realMode", false); ensure(&root, "usedNames", [String]()); ensure(&root, "pendingAwards", [Any]())
        ensure(&root, "matchesPlayedByUserSeasonStart", 0); ensure(&root, "daysSinceAutosave", 0); ensure(&root, "prizePaid", false)
        ensure(&root, "seasonEnded", false); ensure(&root, "dismissalOffers", [Int]()); ensure(&root, "simDetail", "Standard"); ensure(&root, "phase", "active")
        ensure(&root, "totalDaysPlayed", 0); ensure(&root, "matchesPlayedByUser", 0); ensure(&root, "userSeasonResults", [Int]())
        if var players = root["players"] as? [[String: Any]] {
            for i in players.indices {
                ensure(&players[i], "look", ["skin": 1, "hairStyle": 1, "hairColor": 1, "beard": 0, "real": false]); ensure(&players[i], "isReal", false)
                ensure(&players[i], "bonusAppsLeft", 0); ensure(&players[i], "bonusAmount", 0); ensure(&players[i], "bonusToClub", -1)
                ensure(&players[i], "wantsNewContract", false); ensure(&players[i], "monthMinutes", 0); ensure(&players[i], "joinedClub", ["day": 18000])
                ensure(&players[i], "unhappy", false); ensure(&players[i], "recentRatings", [Double]())
            }
            root["players"] = players
        }
        if var clubs = root["clubs"] as? [[String: Any]] {
            for i in clubs.indices { ensure(&clubs[i], "lastXI", [Int]()); ensure(&clubs[i], "fanSatisfaction", 65.0); ensure(&clubs[i], "autoPick", true) }
            root["clubs"] = clubs
        }
    }
}

enum SaveError: Error, LocalizedError {
    case io(String)
    var errorDescription: String? { if case .io(let s) = self { return s }; return nil }
}

/// Reliable multi-slot career saves: LZFSE-compressed JSON written atomically.
enum SaveManager {
    static var directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("FootballManager/Saves", isDirectory: true)
    }()

    static func ensureDir() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    static func url(_ id: String) -> URL { directory.appendingPathComponent(id + ".fmsave") }
    static func metaURL(_ id: String) -> URL { directory.appendingPathComponent(id + ".meta.json") }

    static func encode(_ w: World) throws -> Data {
        let json = try JSONEncoder().encode(w)
        return try (json as NSData).compressed(using: .lzfse) as Data
    }
    static func decode(_ d: Data) throws -> World {
        let json = try (d as NSData).decompressed(using: .lzfse) as Data
        if let w = try? JSONDecoder().decode(World.self, from: json) { return w }
        // older save: fill in fields added by later versions, then try again
        guard var root = try JSONSerialization.jsonObject(with: json) as? [String: Any] else { throw SaveError.io("Save file is not valid.") }
        Migration.patch(&root)
        let fixed = try JSONSerialization.data(withJSONObject: root)
        return try JSONDecoder().decode(World.self, from: fixed)
    }

    @discardableResult
    static func save(_ w: World, auto: Bool, slot: String? = nil) throws -> SaveMeta {
        try ensureDir()
        let id = slot ?? (auto ? w.careerId + ".auto" : w.careerId)
        let data = try encode(w)
        try data.write(to: url(id), options: .atomic)
        let uc = w.userClub
        let meta = SaveMeta(id: id, careerId: w.careerId, careerName: w.careerName, managerName: w.managerName, clubName: uc.name, season: w.season, date: w.date,
                            savedAt: Date(), isAuto: auto, division: uc.division, position: w.position(of: uc.id))
        try JSONEncoder().encode(meta).write(to: metaURL(id), options: .atomic)
        return meta
    }

    static func load(id: String) throws -> World {
        guard let d = try? Data(contentsOf: url(id)) else { throw SaveError.io("Save file not found.") }
        do { return try decode(d) } catch { throw SaveError.io("Save file is damaged: \(error.localizedDescription)") }
    }

    static func list() -> [SaveMeta] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.lastPathComponent.hasSuffix(".meta.json") }.compactMap { try? JSONDecoder().decode(SaveMeta.self, from: Data(contentsOf: $0)) }
            .sorted { $0.savedAt > $1.savedAt }
    }

    static func delete(id: String) {
        try? FileManager.default.removeItem(at: url(id))
        try? FileManager.default.removeItem(at: metaURL(id))
    }
}
