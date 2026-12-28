import EmulatorKit
import Foundation
import ImageIO
import Observation
import UniformTypeIdentifiers

/// Fetches missing box art from the libretro thumbnail collection, a few covers at a time, and
/// stores small copies in Documents/Covers. Observed by the library for its status bar.
@MainActor
@Observable
final class CoverDownloader {
    /// Settings key; on unless the user turned it off.
    nonisolated static let settingKey = "downloadCovers"

    /// Title of the game whose cover started downloading last.
    private(set) var current: String?
    private(set) var done = 0
    private(set) var total = 0
    /// Set for a few seconds when downloading had to stop.
    private(set) var problem: String?
    /// Goes up when a game's cover changes, so its card reloads the image.
    private(set) var versions: [URL: Int] = [:]

    private struct Job { let game: Game, name: String }
    private var queue: [Job] = []
    /// Games already looked up since launch, so ones without a cover are not tried again and again.
    private var handled: Set<URL> = []
    private var catalogs: [ConsoleSystem: Task<CoverCatalog?, Never>] = [:]
    private var workers = 0
    private var failuresInARow = 0

    private static let maxWorkers = 4

    private var isEnabled: Bool { UserDefaults.standard.object(forKey: Self.settingKey) as? Bool ?? true }

    /// Queues every game that has no cover yet.
    func update(_ games: [Game]) {
        guard isEnabled else { return }
        let missing = games.filter { !handled.contains($0.url) && RomLibrary.coverURL(for: $0) == nil }
        handled.formUnion(missing.map(\.url))
        for (system, games) in Dictionary(grouping: missing, by: \.system) {
            Task {
                guard let catalog = await catalog(for: system) else {
                    handled.subtract(games.map(\.url))
                    report("Box art is not available right now.")
                    return
                }
                guard isEnabled else { return }
                let jobs = games.compactMap { game in catalog.match(game.title).map { Job(game: game, name: $0) } }
                queue += jobs
                total += jobs.count
                while workers < min(Self.maxWorkers, queue.count) {
                    workers += 1
                    Task { await work() }
                }
            }
        }
    }

    /// Drops everything not started yet; a later update() looks again.
    func stop() {
        queue = []
        handled = []
    }

    /// Uses an image the user picked as the game's cover.
    func setCover(_ data: Data, for game: Game) {
        guard Self.store(data, for: game) else { return report("That image could not be used.") }
        handled.insert(game.url)
        versions[game.url, default: 0] += 1
    }

    /// Removes a deleted game's cover.
    func forget(_ game: Game) {
        if let url = RomLibrary.coverURL(for: game) { try? FileManager.default.removeItem(at: url) }
        handled.remove(game.url)
    }

    private func work() async {
        while !queue.isEmpty {
            let job = queue.removeFirst()
            current = job.game.displayTitle
            do {
                // A cover picked by hand, or a deleted game, needs no download any more.
                if RomLibrary.coverURL(for: job.game) == nil, FileManager.default.fileExists(atPath: job.game.url.path),
                   try await Self.download(job.name, for: job.game) {
                    versions[job.game.url, default: 0] += 1
                    // The game was deleted during the download.
                    if !FileManager.default.fileExists(atPath: job.game.url.path) { forget(job.game) }
                }
                failuresInARow = 0
            } catch {
                handled.remove(job.game.url)
                failuresInARow += 1
                if failuresInARow >= Self.maxWorkers {
                    stop()
                    report("Box art download stopped. Check your connection.")
                }
            }
            done += 1
        }
        workers -= 1
        if workers == 0 {
            (current, done, total, failuresInARow) = (nil, 0, 0, 0)
        }
    }

    private func report(_ message: String) {
        problem = message
        Task {
            try? await Task.sleep(for: .seconds(5))
            if problem == message { problem = nil }
        }
    }

    // MARK: Network

    private nonisolated static let libretro = "https://thumbnails.libretro.com/"
    private nonisolated static let github = "https://raw.githubusercontent.com/libretro-thumbnails/"

    private func catalog(for system: ConsoleSystem) async -> CoverCatalog? {
        let task = catalogs[system] ?? Task.detached { await Self.loadCatalog(system) }
        catalogs[system] = task
        let catalog = await task.value
        if catalog == nil { catalogs[system] = nil }
        return catalog
    }

    /// The list of covers for a console, kept for 30 days.
    private nonisolated static func loadCatalog(_ system: ConsoleSystem) async -> CoverCatalog? {
        let file = URL.cachesDirectory.appending(path: "covers-\(system.rawValue).html")
        let saved = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if let saved, saved.timeIntervalSinceNow > -30 * 86_400, let html = try? String(contentsOf: file, encoding: .utf8) {
            return CoverCatalog(listing: html)
        }
        guard let url = URL(string: libretro + encode(system.libretroName) + "/Named_Boxarts/"),
              let data = try? await fetch(url) else { return nil }
        let catalog = CoverCatalog(listing: String(decoding: data, as: UTF8.self))
        guard !catalog.isEmpty else { return nil }
        try? data.write(to: file)
        return catalog
    }

    /// Tries both copies of the collection, as each misses some files. False when neither has the cover.
    private nonisolated static func download(_ name: String, for game: Game) async throws -> Bool {
        let folders = [libretro + encode(game.system.libretroName),
                       github + encode(game.system.libretroName.replacingOccurrences(of: " ", with: "_")) + "/master"]
        var failure: Error?
        for folder in folders {
            do {
                if let data = try await image(name, in: folder + "/Named_Boxarts/"), store(data, for: game) { return true }
            } catch {
                failure = error
            }
        }
        if let failure { throw failure }
        return false
    }

    /// Some covers are links: a tiny text file naming another image.
    private nonisolated static func image(_ name: String, in folder: String, links: Int = 0) async throws -> Data? {
        guard let url = URL(string: folder + encode(name) + ".png"), let data = try await fetch(url) else { return nil }
        if data.count < 300, links < 3, let target = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           target.hasSuffix(".png"), !target.contains("/") {
            return try await image(String(target.dropLast(4)), in: folder, links: links + 1)
        }
        return data
    }

    /// Nil when the server does not have the file; throws when it could not be reached.
    private nonisolated static func fetch(_ url: URL) async throws -> Data? {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 30))
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return data
        case 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }

    private nonisolated static func encode(_ name: String) -> String {
        name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_."))) ?? name
    }

    // MARK: Storing

    /// Saves a JPEG at most 600 pixels on its longer side as the game's cover. False if it is no image.
    private nonisolated static func store(_ data: Data, for game: Game) -> Bool {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: 600] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return false }
        let folder = RomLibrary.coversFolder(for: game.system)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return false }
        let old = RomLibrary.coverURL(for: game)
        let file = folder.appending(path: game.title + ".jpg")
        guard (try? output.write(to: file, options: .atomic)) != nil else { return false }
        if let old, old != file { try? FileManager.default.removeItem(at: old) }
        return true
    }
}
