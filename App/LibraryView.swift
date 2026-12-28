import EmulatorKit
import PhotosUI
import SwiftUI

struct LibraryView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(CoverDownloader.settingKey) private var downloadCovers = true
    @State private var library = RomLibrary()
    @State private var covers = CoverDownloader()
    /// The game whose cover is being picked from Photos.
    @State private var coverGame: Game?
    @State private var pickingCover = false
    @State private var photo: PhotosPickerItem?
    @State private var selected: ConsoleSystem = .megaDrive
    @State private var sheet: Sheet?
    @State private var playing: Game?
    @State private var error: String?
    /// Unrecognised files the user chose to skip for now, so we do not ask again until next launch.
    @State private var skipped: Set<URL> = []

    private enum Sheet: Identifiable {
        case settings
        case assign(URL)
        var id: String {
            switch self {
            case .settings: "settings"
            case .assign(let url): "assign-\(url.path)"
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // One page per console: swipe left or right to change.
                TabView(selection: $selected) {
                    ForEach(ConsoleSystem.allCases) { system in
                        SystemPage(system: system, games: library.games[system] ?? [],
                                   play: { playing = $0 }, chooseCover: { (coverGame, pickingCover) = ($0, true) }, delete: delete)
                            .tag(system)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                if covers.total > 0 || covers.problem != nil { CoverStatusBar(covers: covers) }
            }
            .animation(.default, value: covers.total > 0 || covers.problem != nil)
            .navigationTitle(selected.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { sheet = .settings }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Import", systemImage: "plus") { DocumentPicker.present(onPick: importFiles) }
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .settings:
                SettingsView()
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
        .environment(covers)
        .environment(library)
        .fullScreenCover(item: $playing) { game in PlayerView(game: game) { library.setPlayed(true, game) } }
        .photosPicker(isPresented: $pickingCover, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item, let game = coverGame else { return }
            Task {
                covers.setCover((try? await item.loadTransferable(type: Data.self)) ?? Data(), for: game)
                photo = nil
            }
        }
        .onChange(of: library.games) { updateCovers() }
        .onChange(of: scenePhase) { if scenePhase == .active { updateCovers() } }
        .onChange(of: downloadCovers) { if downloadCovers { updateCovers() } else { covers.stop() } }
        .alert("Import problem", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
        } message: {
            Text(error ?? "")
        }
        .onAppear {
            library.reload()
            askAboutNextUnassigned()
        }
    }

    private func updateCovers() {
        covers.update(ConsoleSystem.allCases.flatMap { library.games[$0] ?? [] })
    }

    private func delete(_ game: Game) {
        covers.forget(game)
        library.delete([game])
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

/// Progress of the box art download, at the bottom of the library.
private struct CoverStatusBar: View {
    let covers: CoverDownloader

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let problem = covers.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
            } else {
                HStack {
                    Text("Box art: \(covers.current ?? "")").lineLimit(1)
                    Spacer()
                    Text("\(covers.done) of \(covers.total)").monospacedDigit().foregroundStyle(.secondary)
                }
                ProgressView(value: Double(covers.done), total: Double(max(covers.total, 1)))
            }
        }
        .font(.footnote)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

private struct SystemPage: View {
    let system: ConsoleSystem
    let games: [Game]
    let play: (Game) -> Void
    let chooseCover: (Game) -> Void
    let delete: (Game) -> Void
    @Environment(RomLibrary.self) private var library
    @AppStorage(RomLibrary.showUnplayedKey) private var showUnplayed = true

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
                    Button { play(game) } label: { GameCard(game: game, isNew: showUnplayed && !library.isPlayed(game)) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if showUnplayed {
                                let isPlayed = library.isPlayed(game)
                                Button(isPlayed ? "Mark as Unplayed" : "Mark as Played",
                                       systemImage: isPlayed ? "circle.fill" : "checkmark.circle") {
                                    library.setPlayed(!isPlayed, game)
                                }
                            }
                            Button("Choose Cover…", systemImage: "photo") { chooseCover(game) }
                            Button("Delete", systemImage: "trash", role: .destructive) { delete(game) }
                        }
                }
            }
            .padding([.horizontal, .bottom])
            .padding(.bottom, 60)  // room for the page dots
        }
        .overlay {
            if games.isEmpty {
                ContentUnavailableView("No \(system.displayName) games", systemImage: "gamecontroller",
                                       description: Text("Import with + or copy files to Files → Omega → Roms → \(system.folderName). Swipe for other consoles."))
            }
        }
    }
}

/// A box-shaped cover with the game's name underneath.
private struct GameCard: View {
    let game: Game
    /// Not played yet: shows a blue dot before the name, like iOS does for new apps.
    let isNew: Bool
    @Environment(CoverDownloader.self) private var covers

    /// Width divided by height of the game boxes, about the same for all four consoles.
    private static let boxRatio = 0.7

    var body: some View {
        VStack(spacing: 8) {
            Color.clear
                .aspectRatio(Self.boxRatio, contentMode: .fit)
                .overlay { cover }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            (isNew ? Text("\(Self.dot) \(game.displayTitle)") : Text(game.displayTitle))
                .font(.footnote.weight(.medium))
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.center)
                .accessibilityLabel(isNew ? "\(game.displayTitle), not played yet" : game.displayTitle)
        }
    }

    private static let dot = Text(Image(systemName: "circle.fill")).font(.system(size: 8)).baselineOffset(1.5).foregroundStyle(.blue)

    @ViewBuilder private var cover: some View {
        let version = covers.versions[game.url, default: 0]
        if let url = RomLibrary.coverURL(for: game) {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                placeholder
            }
            .id(version)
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
