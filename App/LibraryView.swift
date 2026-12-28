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
        case picker
        case assign(URL)
        var id: String {
            switch self {
            case .picker: "picker"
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
            .toolbar { Button("Import", systemImage: "plus") { sheet = .picker } }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .picker:
                DocumentPicker(
                    onPick: { urls in
                        self.sheet = nil
                        let report = library.importFiles(urls)
                        if let last = report.placed.last { selected = last }
                        if !report.errors.isEmpty { error = report.errors.joined(separator: "\n") }
                        for url in urls { try? FileManager.default.removeItem(at: url) }  // leftover temporary copies
                        askAboutNextUnassigned()
                    },
                    onCancel: { self.sheet = nil })
                .ignoresSafeArea()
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

    var body: some View {
        List {
            ForEach(games) { game in
                Button(game.title) { play(game) }
            }
            .onDelete { offsets in offsets.map { games[$0] }.forEach(delete) }
        }
        .overlay {
            if games.isEmpty {
                ContentUnavailableView("No \(system.displayName) games", systemImage: "gamecontroller",
                                       description: Text("Import with + or copy files to Files → Omega → Roms → \(system.folderName). Swipe for other consoles."))
            }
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
