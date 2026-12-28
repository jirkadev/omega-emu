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
            .navigationTitle("Omega")
            .toolbar { Button("Import", systemImage: "plus") { importing = true } }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            importFiles(result)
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
            for source in try result.get() {
                guard Emulator.romExtensions.contains(source.pathExtension.lowercased()) else {
                    error = "\(source.lastPathComponent) is not a supported game file."
                    continue
                }
                let scoped = source.startAccessingSecurityScopedResource()
                defer { if scoped { source.stopAccessingSecurityScopedResource() } }
                let target = Self.romDirectory.appending(path: source.lastPathComponent)
                if !FileManager.default.fileExists(atPath: target.path) {
                    try FileManager.default.copyItem(at: source, to: target)
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        reload()
    }
}
