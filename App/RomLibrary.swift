import EmulatorKit
import Foundation
import Observation

struct Game: Identifiable, Hashable {
    let url: URL
    let system: ConsoleSystem
    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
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

        // Game files dropped straight into Roms (or imported before the console folders existed).
        unassigned = []
        for file in contents(of: Self.root) where Self.isGame(file) {
            if let system = ConsoleSystem.detect(url: file) {
                _ = try? place(file, in: system)
            } else {
                unassigned.append(file)
            }
        }

        games = Dictionary(uniqueKeysWithValues: ConsoleSystem.allCases.map { system in
            let found = contents(of: folder(for: system)).filter(Self.isGame)
                .map { Game(url: $0, system: system) }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            return (system, found)
        })
    }

    // MARK: Importing

    struct ImportReport {
        var placed: [ConsoleSystem] = []
        var errors: [String] = []
    }

    /// Imports files the picker copied for us. Source files are moved, so callers should
    /// pass temporary copies only.
    func importFiles(_ urls: [URL]) -> ImportReport {
        var report = ImportReport()
        for source in urls {
            let ext = source.pathExtension.lowercased()
            do {
                if ext == "zip" {
                    let found = try importZip(source, into: &report)
                    if found == 0 { report.errors.append("\(source.lastPathComponent) has no game files.") }
                } else if Emulator.romExtensions.contains(ext) {
                    try importGame(source, into: &report)
                } else {
                    report.errors.append("\(source.lastPathComponent) is not a supported game file.")
                }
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

    func delete(_ game: Game) {
        try? FileManager.default.removeItem(at: game.url)
        reload()
    }

    // MARK: Helpers

    private func importZip(_ zip: URL, into report: inout ImportReport) throws -> Int {
        let scratch = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let files = try ZipArchive.extract(from: zip, extensions: Emulator.romExtensions, to: scratch)
        for file in files { try importGame(file, into: &report) }
        return files.count
    }

    private func importGame(_ file: URL, into report: inout ImportReport) throws {
        if let system = ConsoleSystem.detect(url: file) {
            _ = try place(file, in: system)
            report.placed.append(system)
        } else {
            // Park it in Roms; the library asks which console it belongs to.
            _ = try place(file, in: nil)
        }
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

    private static func isGame(_ url: URL) -> Bool {
        Emulator.romExtensions.contains(url.pathExtension.lowercased())
    }

    private func writePlaceholder(in folder: URL, system: ConsoleSystem) {
        let note = "Put your \(system.displayName) games in this folder (\(system.extensions.map { "." + $0 }.joined(separator: " "))).\nThen open Omega again.\n"
        try? note.write(to: folder.appending(path: Self.placeholderName), atomically: true, encoding: .utf8)
    }
}
