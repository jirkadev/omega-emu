import CLibretro
import Foundation

public struct Frame {
    public let pixels: UnsafePointer<UInt16>
    public let width: Int
    public let height: Int
    public let bytesPerRow: Int
}

public enum PadInput: Int, CaseIterable {
    // Names are Mega Drive buttons, raw values the RetroPad IDs Genesis Plus GX reads for them.
    // On 8-bit systems, b and c are buttons 1 and 2.
    case b = 0, a = 1, mode = 2, start = 3, up = 4, down = 5, left = 6, right = 7
    case c = 8, y = 9, x = 10, z = 11
}

public struct EmulatorError: LocalizedError {
    public let errorDescription: String?
}

/// Wraps the C host. The core keeps global state, so only one instance may be running.
public final class Emulator {
    public static let romExtensions = ["sg", "sms", "gg", "md", "gen", "smd", "bin"]

    private let saveURL: URL

    public var framesPerSecond: Double { omega_fps() }
    public var sampleRate: Double { omega_sample_rate() }

    public init(core: URL, rom: URL, dataDirectory: URL) throws {
        let saves = dataDirectory.appendingPathComponent("Saves", isDirectory: true)
        try FileManager.default.createDirectory(at: saves, withIntermediateDirectories: true)
        saveURL = saves.appendingPathComponent(rom.lastPathComponent + ".srm")
        guard omega_open(core.path, dataDirectory.path, saves.path) else {
            throw EmulatorError(errorDescription: "Could not load the emulator core.")
        }
        guard omega_load_game(rom.path) else {
            omega_close()
            throw EmulatorError(errorDescription: "The core rejected \(rom.lastPathComponent).")
        }
        restoreSRAM()
    }

    public func runFrame() { omega_run_frame() }

    /// Reads interleaved stereo frames. Safe to call from the audio thread.
    public static func readAudio(into buffer: UnsafeMutablePointer<Int16>, frames: Int) -> Int {
        omega_audio_read(buffer, frames)
    }

    public func setButtons(_ buttons: Set<PadInput>) {
        omega_set_buttons(buttons.reduce(0) { $0 | UInt16(1 << $1.rawValue) })
    }

    public var frame: Frame? {
        var width: UInt32 = 0, height: UInt32 = 0
        var pitch = 0
        guard let pixels = omega_frame(&width, &height, &pitch) else { return nil }
        return Frame(pixels: pixels, width: Int(width), height: Int(height), bytesPerRow: pitch)
    }

    public func saveSRAM() {
        var size = 0
        guard let memory = omega_sram(&size), size > 0 else { return }
        try? Data(bytes: memory, count: size).write(to: saveURL, options: .atomic)
    }

    private func restoreSRAM() {
        var size = 0
        guard let memory = omega_sram(&size), let data = try? Data(contentsOf: saveURL) else { return }
        data.withUnsafeBytes { memory.copyMemory(from: $0.baseAddress!, byteCount: min(size, $0.count)) }
    }

    public func stop() {
        saveSRAM()
        omega_close()
    }
}
