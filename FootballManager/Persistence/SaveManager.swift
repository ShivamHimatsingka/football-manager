import Foundation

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
        return try JSONDecoder().decode(World.self, from: json)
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
