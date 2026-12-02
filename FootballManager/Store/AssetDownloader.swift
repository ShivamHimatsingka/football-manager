import Foundation
import AppKit

/// Downloads player portraits and club crests for the real-clubs mode into
/// ~/Library/Application Support/FootballManager/{Photos,Logos}. Files that already exist are skipped,
/// so it can be stopped and resumed. Images belong to their owners (Transfermarkt); private use only.
@MainActor
final class AssetDownloader: ObservableObject {
    static let shared = AssetDownloader()

    @Published private(set) var running = false
    @Published private(set) var done = 0
    @Published private(set) var total = 0
    @Published private(set) var failed = 0
    @Published private(set) var coverage: (photos: Int, photoTotal: Int, crests: Int, crestTotal: Int) = (0, 0, 0, 0)
    private var task: Task<Void, Never>?

    private struct Job: Sendable { let url: URL; let dest: URL }

    nonisolated static var baseDir: URL { RealPlayers.photosDir.deletingLastPathComponent() }
    nonisolated static var photosDir: URL { baseDir.appendingPathComponent("Photos", isDirectory: true) }
    nonisolated static var logosDir: URL { baseDir.appendingPathComponent("Logos", isDirectory: true) }
    nonisolated static func photoFile(_ name: String) -> String { name.replacingOccurrences(of: "/", with: "-") }

    /// Counts what is on disk against what the bundled database has pictures for.
    func refreshCoverage() {
        Task.detached(priority: .utility) {
            let (jobs, totals) = Self.plan(includeExisting: true)
            _ = jobs
            await MainActor.run { self.coverage = totals }
        }
    }

    func start() {
        guard !running else { return }
        running = true; done = 0; failed = 0; total = 0
        task = Task.detached(priority: .utility) { [self] in
            let (jobs, _) = Self.plan(includeExisting: false)
            await MainActor.run { self.total = jobs.count }
            try? FileManager.default.createDirectory(at: Self.photosDir, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: Self.logosDir, withIntermediateDirectories: true)
            let cfg = URLSessionConfiguration.default
            cfg.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120 Safari/537.36"]
            cfg.timeoutIntervalForRequest = 30
            cfg.httpMaximumConnectionsPerHost = 4
            let session = URLSession(configuration: cfg)
            var ok = 0, bad = 0
            // A few downloads at a time keeps it quick without hammering the image server.
            await withTaskGroup(of: Bool.self) { group in
                var it = jobs.makeIterator()
                func addNext() -> Bool {
                    guard let j = it.next() else { return false }
                    group.addTask {
                        guard !Task.isCancelled else { return false }
                        for attempt in 0..<3 {
                            if let (data, resp) = try? await session.data(from: j.url), (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 400, NSImage(data: data) != nil {
                                return (try? data.write(to: j.dest, options: .atomic)) != nil
                            }
                            try? await Task.sleep(for: .milliseconds(600 * (attempt + 1)))
                        }
                        return false
                    }
                    return true
                }
                for _ in 0..<4 { _ = addNext() }
                for await r in group {
                    if r { ok += 1 } else { bad += 1 }
                    if (ok + bad) % 25 == 0 {
                        let (o, b) = (ok, bad)
                        await MainActor.run { self.done = o + b; self.failed = b; if (o + b) % 500 == 0 { LogoCache.cache = [:]; self.refreshCoverage() } }
                    }
                    if Task.isCancelled { group.cancelAll(); break }
                    _ = addNext()
                }
            }
            let (o, b) = (ok, bad)
            await MainActor.run {

                self.done = o + b; self.failed = b; self.running = false
                LogoCache.cache = [:]
                self.refreshCoverage()
            }
        }
    }

    func cancel() { task?.cancel(); task = nil; running = false; LogoCache.cache = [:]; refreshCoverage() }

    /// Every picture the database knows about; with `includeExisting` false, only the missing ones.
    nonisolated private static func plan(includeExisting: Bool) -> ([Job], (Int, Int, Int, Int)) {
        guard let data = RealWorld.load() else { return ([], (0, 0, 0, 0)) }
        let fm = FileManager.default
        let have = Set((try? fm.contentsOfDirectory(atPath: photosDir.path)) ?? [])
        let haveLogos = Set((try? fm.contentsOfDirectory(atPath: logosDir.path)) ?? [])
        var jobs: [Job] = []
        var photoTotal = 0, photos = 0, crestTotal = 0, crests = 0
        var seen = Set<String>()
        for c in data.clubs where !c.logo.isEmpty {
            guard let u = URL(string: c.logo) else { continue }
            crestTotal += 1
            if haveLogos.contains(c.name + ".png") { crests += 1; continue }
            jobs.append(Job(url: u, dest: logosDir.appendingPathComponent(c.name + ".png")))
        }
        // Players: the most important (highest rated) first, so a partial download covers the stars.
        for p in data.players.sorted(by: { $0.ovr > $1.ovr }) where !p.img.isEmpty {
            let file = photoFile(p.name)
            guard seen.insert(file).inserted else { continue }
            photoTotal += 1
            if have.contains(file + ".jpg") || have.contains(file + ".png") || have.contains(file + ".jpeg") { photos += 1; continue }
            // The "header" portrait (139×181) is plenty for the game and a sixth of the full-size file.
            let s = p.img.contains("transfermarkt") ? p.img.replacingOccurrences(of: "/portrait/big/", with: "/portrait/header/") : p.img + "?width=200"
            guard let u = URL(string: s) else { continue }
            jobs.append(Job(url: u, dest: photosDir.appendingPathComponent(file + ".jpg")))
        }
        return (includeExisting ? [] : jobs, (photos, photoTotal, crests, crestTotal))
    }
}
