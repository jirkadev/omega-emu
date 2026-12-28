import EmulatorKit
import Foundation
import Observation

struct Game: Identifiable, Hashable {
    let url: URL
    let system: ConsoleSystem
    /// Short name for the grid, without region tags.
    var displayTitle: String
    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
    /// Identifies the game in saved settings; the full path changes when the app is reinstalled.
    var key: String { system.folderName + "/" + title }
}

/// Documents/Roms/<Console>/<game>. Every supported console has its folder from the start,
/// so people can also copy games in with the Files app.
@MainActor
@Observable
final class RomLibrary {
    static let root = URL.documentsDirectory.appending(path: "Roms")
    static let placeholderName = "Put your ROMs here.txt"

    private(set) var games: [ConsoleSystem: [Game]] = [:]
    /// Game files we could not assign to a console yet. They wait in the Roms folder.
    private(set) var unassigned: [URL] = []

    /// Settings key for the blue dot on unplayed games; on unless the user turned it off.
    static let showUnplayedKey = "showUnplayedDots"
    private static let playedKey = "playedGames"
    /// Keys of the games that were started at least once. All others are unplayed.
    private var played = Set(UserDefaults.standard.stringArray(forKey: playedKey) ?? [])

    func isPlayed(_ game: Game) -> Bool { played.contains(game.key) }

    func setPlayed(_ isPlayed: Bool, _ game: Game) {
        if isPlayed { played.insert(game.key) } else { played.remove(game.key) }
        UserDefaults.standard.set(played.sorted(), forKey: Self.playedKey)
    }

    /// Covers live in Documents/Covers/<Console>/<game title>.png (or jpg), from CoverDownloader
    /// or added by hand.
    nonisolated static let coversRoot = URL.documentsDirectory.appending(path: "Covers")

    nonisolated static func coversFolder(for system: ConsoleSystem) -> URL {
        coversRoot.appending(path: system.folderName, directoryHint: .isDirectory)
    }

    nonisolated static func coverURL(for game: Game) -> URL? {
        let folder = coversFolder(for: game.system)
        return ["png", "jpg", "jpeg"].lazy
            .map { folder.appending(path: game.title + "." + $0) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    func folder(for system: ConsoleSystem) -> URL {
        Self.root.appending(path: system.folderName, directoryHint: .isDirectory)
    }

    // MARK: Scanning

    /// Creates the console folders, files loose games into them, and lists everything.
    func reload() {
        let fm = FileManager.default
        for system in ConsoleSystem.allCases {
            let folder = folder(for: system)
            let isNew = !fm.fileExists(atPath: folder.path)
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if isNew { writePlaceholder(in: folder, system: system) }
        }

        // Anything dropped straight into Roms: unpack archives and bundles, zip loose ROMs,
        // then file each single-ROM zip by its console (or ask).
        for file in contents(of: Self.root) where Self.isGame(file) {
            if Self.isZip(file) && Self.isSingleROM(file) { continue }
            var ignored = ImportReport()
            _ = try? ingest(file, into: &ignored)
        }
        unassigned = []
        // Archives that failed to open stay in Roms untouched and are not offered for assignment.
        for file in contents(of: Self.root) where Self.isGame(file) && (!Self.isArchive(file) || (Self.isZip(file) && Self.isSingleROM(file))) {
            if let system = detect(file) {
                _ = try? place(file, in: system)
            } else {
                unassigned.append(file)
            }
        }

        games = Dictionary(uniqueKeysWithValues: ConsoleSystem.allCases.map { system in
            var found = contents(of: folder(for: system)).filter(Self.isGame).map { url in
                Game(url: url, system: system,
                     displayTitle: CoverCatalog.displayTitle(url.deletingPathExtension().lastPathComponent))
            }
            // Two releases of one game keep their full names, so they can be told apart.
            let counts = Dictionary(grouping: found, by: \.displayTitle).mapValues(\.count)
            for i in found.indices where counts[found[i].displayTitle]! > 1 { found[i].displayTitle = found[i].title }
            found.sort { $0.displayTitle.localizedStandardCompare($1.displayTitle) == .orderedAscending }
            return (system, found)
        })

        // A removed game counts as new if it is added again.
        let left = played.intersection(games.values.joined().map(\.key))
        if left != played {
            played = left
            UserDefaults.standard.set(played.sorted(), forKey: Self.playedKey)
        }
    }

    // MARK: Importing

    struct ImportReport {
        var placed: [ConsoleSystem] = []
        var errors: [String] = []
    }

    /// Imports files the picker copied for us: games, zips, zips inside zips. Every game ends up
    /// as its own zip in its console's folder. Sources are moved or removed, so callers should
    /// pass temporary copies only.
    func importFiles(_ urls: [URL]) -> ImportReport {
        var report = ImportReport()
        for source in urls {
            guard Self.isGame(source) else {
                report.errors.append("\(source.lastPathComponent) is not a supported game file.")
                continue
            }
            do {
                if try ingest(source, into: &report) == 0 { report.errors.append("\(source.lastPathComponent) has no game files.") }
            } catch {
                report.errors.append("\(source.lastPathComponent): \(error.localizedDescription)")
            }
        }
        reload()
        return report
    }

    /// Moves a game that could not be recognised into the console the user picked.
    func assign(_ file: URL, to system: ConsoleSystem) throws {
        _ = try place(file, in: system)
        reload()
    }

    /// Deletes the games' files and returns the ones that are still there. Saves are kept.
    @discardableResult
    func delete(_ games: [Game]) -> [Game] {
        for game in games { try? FileManager.default.removeItem(at: game.url) }
        reload()
        return games.filter { FileManager.default.fileExists(atPath: $0.url.path) }
    }

    // MARK: Helpers

    private static let maxDepth = 4

    /// Stores every game found in `file` and returns how many. A zip with exactly one game is kept as
    /// it is; bigger or nested archives are opened; loose games are zipped to save space.
    private func ingest(_ file: URL, depth: Int = 0, into report: inout ImportReport) throws -> Int {
        guard Self.isArchive(file) else { return try ingestROM(file, into: &report) }
        guard depth < Self.maxDepth else { throw ZipArchive.ZipError.unsupported("archives nested too deep") }
        let scratch = try makeScratch()
        defer { try? FileManager.default.removeItem(at: scratch) }
        let found = try Self.isSevenZip(file)
            ? SevenZip.extract(from: file, extensions: Emulator.romExtensions + ["zip", "7z"], to: scratch)
            : ZipArchive.extract(from: file, extensions: Emulator.romExtensions + ["zip", "7z"], to: scratch)
        let roms = found.filter { !Self.isArchive($0) }
        if Self.isZip(file) && roms.count == 1 && found.count == 1 {
            let system = ConsoleSystem.detect(url: roms[0])
            _ = try place(file, in: system)
            if let system { report.placed.append(system) }
            return 1
        }
        var count = 0
        for inner in found { count += try ingest(inner, depth: depth + 1, into: &report) }
        try? FileManager.default.removeItem(at: file)
        return count
    }

    /// Zips a loose game and files it.
    private func ingestROM(_ rom: URL, into report: inout ImportReport) throws -> Int {
        let system = ConsoleSystem.detect(url: rom)
        let scratch = try makeScratch()
        defer { try? FileManager.default.removeItem(at: scratch) }
        let zip = scratch.appending(path: rom.deletingPathExtension().lastPathComponent + ".zip")
        try ZipArchive.create(zip: zip, containing: rom)
        _ = try place(zip, in: system)
        try? FileManager.default.removeItem(at: rom)
        if let system { report.placed.append(system) }
        return 1
    }

    /// Console of a game file in the Roms root: from its header, looking inside zips.
    private func detect(_ file: URL) -> ConsoleSystem? {
        guard Self.isZip(file) else { return ConsoleSystem.detect(url: file) }
        guard let scratch = try? makeScratch() else { return nil }
        defer { try? FileManager.default.removeItem(at: scratch) }
        let roms = (try? ZipArchive.extract(from: file, extensions: Emulator.romExtensions, to: scratch)) ?? []
        return roms.first.flatMap { ConsoleSystem.detect(url: $0) }
    }

    private func makeScratch() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Moves `file` into the console's folder (or the Roms root for `nil`). An existing file wins.
    private func place(_ file: URL, in system: ConsoleSystem?) throws -> URL {
        let folder = system.map(folder(for:)) ?? Self.root
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appending(path: file.lastPathComponent)
        if file.standardizedFileURL == target.standardizedFileURL { return target }
        if FileManager.default.fileExists(atPath: target.path) {
            try? FileManager.default.removeItem(at: file)
        } else {
            try FileManager.default.moveItem(at: file, to: target)
        }
        return target
    }

    private func contents(of directory: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    }

    private static func isZip(_ url: URL) -> Bool { url.pathExtension.lowercased() == "zip" }

    private static func isSevenZip(_ url: URL) -> Bool { url.pathExtension.lowercased() == "7z" }
    private static func isArchive(_ url: URL) -> Bool { isZip(url) || isSevenZip(url) }

    private static func isGame(_ url: URL) -> Bool {
        isArchive(url) || Emulator.romExtensions.contains(url.pathExtension.lowercased())
    }

    /// True for a zip that holds one game and nothing nested, so it can be filed unchanged.
    private static func isSingleROM(_ zip: URL) -> Bool {
        guard let data = try? Data(contentsOf: zip, options: .mappedIfSafe),
              let entries = try? ZipArchive.entries(in: data) else { return false }
        let names = entries.map { ($0.name as NSString) }.filter {
            !$0.hasSuffix("/") && !$0.lastPathComponent.hasPrefix(".") && !$0.hasPrefix("__MACOSX")
        }
        let exts = names.map { $0.pathExtension.lowercased() }
        return exts.filter(Emulator.romExtensions.contains).count == 1 && !exts.contains("zip")
    }

    private func writePlaceholder(in folder: URL, system: ConsoleSystem) {
        let note = "Put your \(system.displayName) games in this folder (zip or \(system.extensions.map { "." + $0 }.joined(separator: " "))).\nThen open Omega again.\n"
        try? note.write(to: folder.appending(path: Self.placeholderName), atomically: true, encoding: .utf8)
    }
}
