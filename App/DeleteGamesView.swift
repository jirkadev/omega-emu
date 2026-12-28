import EmulatorKit
import SwiftUI

/// Settings page that deletes all games, or all games of one console. Saves are kept.
struct DeleteGamesView: View {
    @Environment(RomLibrary.self) private var library
    @Environment(CoverDownloader.self) private var covers
    @State private var sizes: [ConsoleSystem: Int64] = [:]
    /// What the open question is about.
    @State private var pending: [ConsoleSystem] = []
    @State private var asking = false
    @State private var failed = 0

    var body: some View {
        Form {
            Section {
                ForEach(ConsoleSystem.allCases) { system in
                    row(system.displayName, systems: [system]).tint(.primary)
                }
            } footer: {
                Text("Tap a console to delete all its games. Their covers are deleted too. Your saved progress is kept.")
            }
            Section {
                row("Delete All Games", systems: ConsoleSystem.allCases).tint(.red)
            }
        }
        .navigationTitle("Delete Games")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: measure)
        .alert(question, isPresented: $asking) {
            Button("Delete", role: .destructive, action: deletePending)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone. Your saved progress is kept.")
        }
        .alert("\(Self.count(failed)) could not be deleted.", isPresented: Binding(get: { failed > 0 }, set: { if !$0 { failed = 0 } })) {}
    }

    private func row(_ title: String, systems: [ConsoleSystem]) -> some View {
        let count = games(systems).count
        let size = systems.reduce(0) { $0 + sizes[$1, default: 0] }
        return Button {
            pending = systems
            asking = true
        } label: {
            LabeledContent(title, value: count == 0 ? "No games" : "\(Self.count(count)), \(size.formatted(.byteCount(style: .file)))")
        }
        .disabled(count == 0)
    }

    private var question: String {
        let count = games(pending).count
        guard pending.count == 1 else { return "Delete all games (\(count))?" }
        return "Delete \(count) \(pending[0].displayName) \(count == 1 ? "game" : "games")?"
    }

    private static func count(_ count: Int) -> String { count == 1 ? "1 game" : "\(count) games" }

    private func games(_ systems: [ConsoleSystem]) -> [Game] {
        systems.flatMap { library.games[$0] ?? [] }
    }

    private func deletePending() {
        let deleted = games(pending)
        let left = library.delete(deleted)
        for game in deleted where !left.contains(game) { covers.forget(game) }
        measure()
        failed = left.count
    }

    private func measure() {
        sizes = library.games.mapValues { games in
            games.reduce(0) { $0 + Int64((try? $1.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        }
    }
}
