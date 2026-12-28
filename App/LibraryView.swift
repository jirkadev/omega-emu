import EmulatorKit
import SwiftUI

struct LibraryView: View {
    @State private var library = RomLibrary()
    @State private var selected: ConsoleSystem = .megaDrive
    @State private var sheet: Sheet?
    @State private var playing: Game?
    @State private var error: String?
    /// Unrecognised files the user chose to skip for now, so we do not ask again until next launch.
    @State private var skipped: Set<URL> = []

    private enum Sheet: Identifiable {
        case assign(URL)
        var id: String {
            switch self {
            case .assign(let url): "assign-\(url.path)"
            }
        }
    }

    /// "v0.1 · built 2026-12-28 12:30", from the version and the timestamp build number set by make-ipa.sh.
    private static let buildLabel: String = {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? ""
        guard build.count == 12 else { return "v\(version) (\(build))" }
        let d = Array(build)
        return "v\(version) · built \(String(d[0..<4]))-\(String(d[4..<6]))-\(String(d[6..<8])) \(String(d[8..<10])):\(String(d[10..<12]))"
    }()

    var body: some View {
        NavigationStack {
            // One page per console: swipe left or right to change.
            TabView(selection: $selected) {
                ForEach(ConsoleSystem.allCases) { system in
                    SystemPage(system: system, games: library.games[system] ?? [],
                               play: { playing = $0 }, delete: library.delete)
                        .tag(system)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .safeAreaInset(edge: .bottom) {
                Text(Self.buildLabel).font(.footnote).foregroundStyle(.secondary).padding(.bottom, 28)
            }
            .navigationTitle(selected.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Tap imports; touch and hold offers the folder change.
                Menu("Import", systemImage: "plus") {
                    Button("Change Import Folder…", systemImage: "folder") {
                        DocumentPicker.changeFolder(onPick: importFiles)
                    }
                } primaryAction: {
                    DocumentPicker.present(onPick: importFiles)
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .assign(let file):
                AssignSystemView(file: file) { system in
                    self.sheet = nil
                    if let system {
                        do {
                            try library.assign(file, to: system)
                            selected = system
                        } catch {
                            self.error = error.localizedDescription
                        }
                    } else {
                        skipped.insert(file)
                    }
                    askAboutNextUnassigned()
                }
            }
        }
        .fullScreenCover(item: $playing) { PlayerView(game: $0) }
        .alert("Import problem", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
        } message: {
            Text(error ?? "")
        }
        .onAppear {
            library.reload()
            askAboutNextUnassigned()
        }
    }

    private func importFiles(_ urls: [URL]) {
        let report = library.importFiles(urls)
        if let last = report.placed.last { selected = last }
        if !report.errors.isEmpty { error = report.errors.joined(separator: "\n") }
        for url in urls { try? FileManager.default.removeItem(at: url) }  // leftover temporary copies
        askAboutNextUnassigned()
    }

    /// Asks which console the next unrecognised game belongs to. Waits a moment so a
    /// sheet that is closing does not swallow the new one.
    private func askAboutNextUnassigned() {
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard sheet == nil, let file = library.unassigned.first(where: { !skipped.contains($0) }) else { return }
            sheet = .assign(file)
        }
    }
}

private struct SystemPage: View {
    let system: ConsoleSystem
    let games: [Game]
    let play: (Game) -> Void
    let delete: (Game) -> Void

    private let columns = [GridItem(.adaptive(minimum: 120, maximum: 190), spacing: 16, alignment: .top)]

    var body: some View {
        ScrollView {
            if !games.isEmpty {
                Text(games.count == 1 ? "1 game" : "\(games.count) games")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal)
            }
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(games) { game in
                    Button { play(game) } label: { GameCard(game: game) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) { delete(game) }
                        }
                }
            }
            .padding([.horizontal, .bottom])
            .padding(.bottom, 60)  // room for the page dots and build label
        }
        .overlay {
            if games.isEmpty {
                ContentUnavailableView("No \(system.displayName) games", systemImage: "gamecontroller",
                                       description: Text("Import with + or copy files to Files → Omega → Roms → \(system.folderName). Swipe for other consoles."))
            }
        }
    }
}

/// A cartridge-shaped cover with the game's name underneath.
private struct GameCard: View {
    let game: Game

    var body: some View {
        VStack(spacing: 8) {
            Color.clear
                .aspectRatio(game.system.coverAspectRatio, contentMode: .fit)
                .overlay { cover }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            Text(game.title)
                .font(.footnote.weight(.medium))
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var cover: some View {
        if let url = RomLibrary.coverURL(for: game) {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                placeholder
            }
        } else {
            placeholder
        }
    }

    /// Shown until a game has a cover.
    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [game.system.tint, game.system.tint.opacity(0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 6) {
                Image(systemName: "gamecontroller.fill").font(.title)
                Text(game.system.displayName).font(.caption2.weight(.semibold))
            }
            .foregroundStyle(.white.opacity(0.85))
        }
    }
}

private extension ConsoleSystem {
    var tint: Color {
        switch self {
        case .megaDrive: .indigo
        case .masterSystem: .red
        case .gameGear: .teal
        case .sg1000: .orange
        }
    }
}

private struct AssignSystemView: View {
    let file: URL
    let choose: (ConsoleSystem?) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ConsoleSystem.allCases) { system in
                        Button(system.displayName) { choose(system) }
                    }
                } header: {
                    Text("Omega could not tell which console “\(file.deletingPathExtension().lastPathComponent)” is for. Pick one.")
                        .textCase(nil)
                }
            }
            .navigationTitle("Which console?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Skip") { choose(nil) } }
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled()
    }
}
