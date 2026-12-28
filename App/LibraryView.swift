import EmulatorKit
import SwiftUI
import UniformTypeIdentifiers

struct Game: Identifiable, Hashable {
    let url: URL
    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
    var system: String {
        switch url.pathExtension.lowercased() {
        case "sg": "SG-1000"
        case "sms": "Master System"
        case "gg": "Game Gear"
        default: "Mega Drive"
        }
    }
}

struct LibraryView: View {
    @State private var games: [Game] = []
    @State private var importing = false
    @State private var playing: Game?
    @State private var error: String?

    /// "v0.1 · built 2026-12-28 12:30", from the version and the timestamp build number set by make-ipa.sh.
    private static let buildLabel: String = {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? ""
        guard build.count == 12 else { return "v\(version) (\(build))" }
        let d = Array(build)
        return "v\(version) · built \(String(d[0..<4]))-\(String(d[4..<6]))-\(String(d[6..<8])) \(String(d[8..<10])):\(String(d[10..<12]))"
    }()

    private static let romDirectory = URL.documentsDirectory.appending(path: "Roms")

    var body: some View {
        NavigationStack {
            List {
                ForEach(Dictionary(grouping: games, by: \.system).sorted { $0.key < $1.key }, id: \.key) { system, games in
                    Section(system) {
                        ForEach(games) { game in
                            Button(game.title) { playing = game }
                        }
                        .onDelete { offsets in
                            for index in offsets { try? FileManager.default.removeItem(at: games[index].url) }
                            reload()
                        }
                    }
                }
            }
            .overlay {
                if games.isEmpty {
                    ContentUnavailableView("No games yet", systemImage: "gamecontroller",
                                           description: Text("Import your own game files with the + button."))
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text(Self.buildLabel).font(.footnote).foregroundStyle(.secondary).padding(.bottom, 4)
            }
            .navigationTitle("Omega")
            .toolbar { Button("Import", systemImage: "plus") { importing = true } }
        }
        .sheet(isPresented: $importing) {
            DocumentPicker(
                onPick: { urls in
                    importing = false
                    importFiles(.success(urls))
                    for url in urls { try? FileManager.default.removeItem(at: url) }  // temporary copies
                },
                onCancel: { importing = false })
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $playing) { PlayerView(game: $0) }
        .alert("Import failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
        } message: {
            Text(error ?? "")
        }
        .onAppear(perform: reload)
    }

    private func reload() {
        try? FileManager.default.createDirectory(at: Self.romDirectory, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.romDirectory, includingPropertiesForKeys: nil)) ?? []
        games = files.filter { Emulator.romExtensions.contains($0.pathExtension.lowercased()) }
            .map(Game.init)
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        do {
            let sources = try result.get()
            for source in sources {
                let scoped = source.startAccessingSecurityScopedResource()
                defer { if scoped { source.stopAccessingSecurityScopedResource() } }
                let ext = source.pathExtension.lowercased()
                if ext == "zip" {
                    let added = try ZipArchive.extract(from: source, extensions: Emulator.romExtensions, to: Self.romDirectory)
                    if added.isEmpty { error = "\(source.lastPathComponent) has no new game files." }
                } else if Emulator.romExtensions.contains(ext) {
                    let target = Self.romDirectory.appending(path: source.lastPathComponent)
                    if !FileManager.default.fileExists(atPath: target.path) {
                        try FileManager.default.copyItem(at: source, to: target)
                    }
                } else {
                    error = "\(source.lastPathComponent) is not a supported game file."
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        reload()
    }
}
