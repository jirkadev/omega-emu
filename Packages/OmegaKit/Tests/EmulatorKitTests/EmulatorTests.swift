import XCTest
@testable import EmulatorKit

/// Needs a macOS build of the core: Cores/scripts/build-core.sh macosx
final class EmulatorTests: XCTestCase {
    /// A tiny original Master System ROM: turns the whole screen red.
    private func testROM() -> Data {
        var code: [UInt8] = [0xF3, 0x31, 0xF0, 0xDF] // di; ld sp,$DFF0
        func out(_ port: UInt8, _ value: UInt8) { code += [0x3E, value, 0xD3, port] }
        for (register, value) in [(0, 0x04), (1, 0x00), (2, 0xFF), (5, 0xFF), (7, 0x00)] {
            out(0xBF, UInt8(value)); out(0xBF, 0x80 | UInt8(register))
        }
        out(0xBF, 0x10); out(0xBF, 0xC0) // CRAM address 16, the backdrop colour
        out(0xBE, 0x03)                  // red
        // The display stays off, so the whole screen shows the backdrop.
        code += [0x18, 0xFE]             // loop forever
        var rom = Data(code)
        rom.append(Data(count: 0x8000 - code.count))
        return rom
    }

    func testRunsAndRendersRed() throws {
        let root = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../..").standardized
        let core = root.appendingPathComponent("build/cores/macosx/genesis_plus_gx_libretro.dylib")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: core.path), "core not built")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let rom = dir.appendingPathComponent("red.sms")
        try testROM().write(to: rom)

        let emulator = try Emulator(core: core, rom: rom, dataDirectory: dir)
        defer { emulator.stop() }
        for _ in 0..<30 { emulator.runFrame() }

        let frame = try XCTUnwrap(emulator.frame)
        let middle = frame.height / 2 * frame.bytesPerRow / 2 + frame.width / 2
        XCTAssertEqual(frame.pixels[middle], 0xF800)
        XCTAssertGreaterThan(emulator.framesPerSecond, 49)
        XCTAssertGreaterThan(emulator.sampleRate, 0)
    }
}
