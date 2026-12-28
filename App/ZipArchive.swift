import Compression
import Foundation

/// Minimal read-only ZIP reader (stored and deflate entries, no ZIP64, no encryption).
enum ZipArchive {
    enum ZipError: LocalizedError {
        case notAZip, unsupported(String), corrupt(String)
        var errorDescription: String? {
            switch self {
            case .notAZip: "The file is not a valid zip archive."
            case .unsupported(let what): "Unsupported zip feature: \(what)."
            case .corrupt(let name): "The zip entry \(name) is damaged."
            }
        }
    }

    struct Entry {
        let name: String
        let method: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localOffset: Int
    }

    /// Extracts entries whose file extension is in `extensions` into `directory`.
    /// Entry paths are flattened to their last component, so nothing can escape `directory`.
    /// Existing files are left alone. Returns the extracted URLs.
    static func extract(from url: URL, extensions: [String], to directory: URL) throws -> [URL] {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        var extracted: [URL] = []
        for entry in try entries(in: data) {
            let name = (entry.name as NSString).lastPathComponent
            guard !entry.name.hasSuffix("/"), !name.hasPrefix("."), !entry.name.hasPrefix("__MACOSX"),
                  extensions.contains((name as NSString).pathExtension.lowercased()) else { continue }
            let target = directory.appending(path: name)
            if FileManager.default.fileExists(atPath: target.path) { continue }
            try contents(of: entry, in: data).write(to: target, options: .atomic)
            extracted.append(target)
        }
        return extracted
    }

    static func entries(in data: Data) throws -> [Entry] {
        // End of central directory record: 22 bytes plus a comment of up to 65535 bytes.
        guard data.count >= 22 else { throw ZipError.notAZip }
        var eocd = -1
        var i = data.count - 22
        while i >= max(0, data.count - 22 - 65535) {
            if u32(data, i) == 0x0605_4b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.notAZip }
        let count = Int(u16(data, eocd + 10))
        var offset = Int(u32(data, eocd + 16))
        if count == 0xFFFF || offset == 0xFFFF_FFFF { throw ZipError.unsupported("ZIP64") }

        var result: [Entry] = []
        for _ in 0..<count {
            guard offset + 46 <= data.count, u32(data, offset) == 0x0201_4b50 else { throw ZipError.notAZip }
            let flags = u16(data, offset + 8)
            let nameLength = Int(u16(data, offset + 28))
            let extraLength = Int(u16(data, offset + 30))
            let commentLength = Int(u16(data, offset + 32))
            guard offset + 46 + nameLength <= data.count else { throw ZipError.notAZip }
            if flags & 1 != 0 { throw ZipError.unsupported("encryption") }
            let nameBytes = data.subdata(in: offset + 46..<offset + 46 + nameLength)
            result.append(Entry(
                name: String(data: nameBytes, encoding: .utf8) ?? String(decoding: nameBytes, as: UTF8.self),
                method: u16(data, offset + 10),
                compressedSize: Int(u32(data, offset + 20)),
                uncompressedSize: Int(u32(data, offset + 24)),
                localOffset: Int(u32(data, offset + 42))))
            offset += 46 + nameLength + extraLength + commentLength
        }
        return result
    }

    static func contents(of entry: Entry, in data: Data) throws -> Data {
        let header = entry.localOffset
        guard header + 30 <= data.count, u32(data, header) == 0x0403_4b50 else { throw ZipError.corrupt(entry.name) }
        let start = header + 30 + Int(u16(data, header + 26)) + Int(u16(data, header + 28))
        let end = start + entry.compressedSize
        guard end <= data.count else { throw ZipError.corrupt(entry.name) }
        let payload = data.subdata(in: start..<end)

        switch entry.method {
        case 0:
            return payload
        case 8:
            var output = Data(count: entry.uncompressedSize)
            let written = output.withUnsafeMutableBytes { out in
                payload.withUnsafeBytes { input in
                    guard let outBase = out.bindMemory(to: UInt8.self).baseAddress,
                          let inBase = input.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    // COMPRESSION_ZLIB is raw deflate, which is what zip stores.
                    return compression_decode_buffer(outBase, out.count, inBase, input.count, nil, COMPRESSION_ZLIB)
                }
            }
            guard written == entry.uncompressedSize else { throw ZipError.corrupt(entry.name) }
            return output
        default:
            throw ZipError.unsupported("compression method \(entry.method)")
        }
    }

    private static func u16(_ data: Data, _ at: Int) -> UInt16 {
        UInt16(data[data.startIndex + at]) | UInt16(data[data.startIndex + at + 1]) << 8
    }

    private static func u32(_ data: Data, _ at: Int) -> UInt32 {
        UInt32(u16(data, at)) | UInt32(u16(data, at + 2)) << 16
    }
}
