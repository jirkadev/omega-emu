import CLzma
import Foundation

/// Reads `.7z` archives with the bundled LZMA SDK. Unpacks into memory one solid block at a time,
/// so the limits below keep a damaged or hostile archive from using all of the device's memory.
public enum SevenZip {
    public struct Failure: LocalizedError {
        public let errorDescription: String?
    }

    public static let maxEntryBytes: UInt64 = 256 << 20
    public static let maxTotalBytes: UInt64 = 512 << 20

    /// Extracts files with one of `extensions` into `directory` (paths flattened) and returns their URLs.
    public static func extract(from archive: URL, extensions: [String], to directory: URL) throws -> [URL] {
        final class Collector { var urls: [URL] = [] }
        let collector = Collector()
        let result = omega_7z_extract(
            archive.path, directory.path, extensions.joined(separator: ","), maxEntryBytes, maxTotalBytes,
            { path, context in
                guard let path, let context else { return }
                Unmanaged<Collector>.fromOpaque(context).takeUnretainedValue().urls.append(URL(fileURLWithPath: String(cString: path)))
            },
            Unmanaged.passUnretained(collector).toOpaque())
        guard result >= 0 else {
            let reason = switch result {
            case Int32(OMEGA_7Z_OPEN): "cannot be opened"
            case Int32(OMEGA_7Z_TOO_LARGE): "is too large to unpack"
            case Int32(OMEGA_7Z_UNSUPPORTED): "uses a 7z feature that is not supported (encryption?)"
            case Int32(OMEGA_7Z_WRITE): "could not be unpacked (no space left?)"
            case Int32(OMEGA_7Z_MEMORY): "needs more memory than is available"
            default: "is not a valid 7z archive"
            }
            throw Failure(errorDescription: "\(archive.lastPathComponent) \(reason).")
        }
        return collector.urls
    }
}
