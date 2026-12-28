import Foundation

/// A console the bundled core can run. Also the name of its folder inside Roms.
public enum ConsoleSystem: String, CaseIterable, Identifiable, Hashable, Sendable {
    case megaDrive, masterSystem, gameGear, sg1000

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .megaDrive: "Mega Drive"
        case .masterSystem: "Master System"
        case .gameGear: "Game Gear"
        case .sg1000: "SG-1000"
        }
    }

    public var folderName: String { displayName }

    /// Width divided by height of the cartridge front, so covers keep the real shape of each system.
    /// Estimates from the cartridges' label areas; change them here if a system looks off.
    public var coverAspectRatio: Double {
        switch self {
        case .megaDrive: 0.80
        case .masterSystem: 0.72
        case .gameGear: 0.88
        case .sg1000: 0.75
        }
    }

    /// File extensions people use for this system. `bin` is shared, so it is not listed here.
    public var extensions: [String] {
        switch self {
        case .megaDrive: ["md", "gen", "smd", "bin"]
        case .masterSystem: ["sms"]
        case .gameGear: ["gg"]
        case .sg1000: ["sg"]
        }
    }

    // MARK: Detection

    /// Bytes needed from the start of a ROM to look at every header we check.
    public static let headerLength = 0x8000

    /// Works out the system from the ROM header, then from the file extension.
    /// Returns nil when it cannot tell (for example a `.bin` without a Mega Drive header).
    public static func detect(header: Data, fileExtension: String) -> ConsoleSystem? {
        let bytes = [UInt8](header.prefix(headerLength))

        // Master System / Game Gear: "TMR SEGA" near the end of the first 8, 16 or 32 KB.
        for offset in [0x7FF0, 0x3FF0, 0x1FF0] where bytes.count >= offset + 16 {
            guard bytes[offset..<offset + 8].elementsEqual("TMR SEGA".utf8) else { continue }
            switch bytes[offset + 15] >> 4 {
            case 5, 6, 7: return .gameGear
            case 3, 4: return .masterSystem
            default: break
            }
        }

        // Mega Drive: text at 0x100 such as "SEGA MEGA DRIVE" or "SEGA GENESIS".
        if bytes.count >= 0x110 {
            let text = String(decoding: bytes[0x100..<0x110], as: UTF8.self)
                .trimmingCharacters(in: .whitespaces).uppercased()
            if text.hasPrefix("SEGA 32X") || text.hasPrefix("SEGA PICO") { return nil }  // not supported by this core
            if text.hasPrefix("SEGA") { return .megaDrive }
        }

        // No usable header: fall back to the extension. `bin` is ambiguous, so it stays unknown.
        switch fileExtension.lowercased() {
        case "md", "gen", "smd": return .megaDrive  // .smd is interleaved, so its header is scrambled
        case "sms": return .masterSystem
        case "gg": return .gameGear
        case "sg": return .sg1000
        default: return nil
        }
    }

    /// Reads the start of the file and detects the system.
    public static func detect(url: URL) -> ConsoleSystem? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let header = (try? handle.read(upToCount: headerLength)) ?? Data()
        return detect(header: header, fileExtension: url.pathExtension)
    }
}
