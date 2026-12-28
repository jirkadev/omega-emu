import EmulatorKit
import SwiftUI

struct PlayerView: View {
    let game: Game
    /// Called when the game runs, not when it fails to open.
    let onStart: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = Session()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let emulator = session.emulator {
                GameView(emulator: emulator, input: session.input)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .frame(maxHeight: .infinity)
                TouchControls(input: session.input).ignoresSafeArea()
            } else if let error = session.error {
                Text(error).foregroundStyle(.white).padding()
            }
        }
        .overlay(alignment: .topLeading) {
            // The frame is inside the label so all of it takes taps, not just the glyph.
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .modifier(GlassCircle())
                    .padding(12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            session.start(game)
            if session.emulator != nil { onStart() }
        }
        .onDisappear { session.stop() }
        .onChange(of: scenePhase) { _, phase in session.setActive(phase == .active) }
    }
}

/// The round glass background iOS gives toolbar buttons, for a button outside a toolbar.
private struct GlassCircle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.interactive(), in: .circle)
        } else {
            content.background(.ultraThinMaterial, in: Circle())
        }
    }
}

@Observable
final class Session {
    private(set) var emulator: Emulator?
    private(set) var error: String?
    let input = InputState()
    private var audio: AudioOutput?
    /// Holds the game unpacked from its zip while it plays.
    private var scratch: URL?

    func start(_ game: Game) {
        guard emulator == nil else { return }
        guard let core = Bundle.main.privateFrameworksURL?
            .appending(path: "genesis_plus_gx.framework/genesis_plus_gx") else { return }
        do {
            let emulator = try Emulator(core: core, rom: try unpack(game.url), dataDirectory: .documentsDirectory)
            audio = try? AudioOutput(sampleRate: emulator.sampleRate)
            self.emulator = emulator
            UIApplication.shared.isIdleTimerDisabled = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// The core reads a plain file, so a zipped game is unpacked to a temporary folder first.
    private func unpack(_ url: URL) throws -> URL {
        guard url.pathExtension.lowercased() == "zip" else { return url }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        scratch = folder
        guard let rom = try ZipArchive.extract(from: url, extensions: Emulator.romExtensions, to: folder).first else {
            throw ZipArchive.ZipError.corrupt(url.lastPathComponent)
        }
        return rom
    }

    func setActive(_ active: Bool) {
        if active { audio?.resume() } else { emulator?.saveSRAM(); audio?.pause() }
    }

    func stop() {
        audio?.pause()
        audio = nil
        emulator?.stop()
        emulator = nil
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
        scratch = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
