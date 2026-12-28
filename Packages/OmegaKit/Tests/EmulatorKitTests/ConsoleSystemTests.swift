import XCTest
@testable import EmulatorKit

final class ConsoleSystemTests: XCTestCase {
    private func megaDriveROM(_ text: String = "SEGA MEGA DRIVE ") -> Data {
        var rom = Data(count: 0x200)
        rom.replaceSubrange(0x100..<0x100 + text.utf8.count, with: Array(text.utf8))
        return rom
    }

    private func masterSystemROM(region: UInt8, headerAt offset: Int = 0x7FF0) -> Data {
        var rom = Data(count: 0x8000)
        rom.replaceSubrange(offset..<offset + 8, with: Array("TMR SEGA".utf8))
        rom[offset + 15] = region << 4
        return rom
    }

    func testMegaDriveHeaders() {
        for text in ["SEGA MEGA DRIVE ", "SEGA GENESIS    ", " SEGA MEGA DRIVE"] {
            XCTAssertEqual(ConsoleSystem.detect(header: megaDriveROM(text), fileExtension: "bin"), .megaDrive, text)
        }
    }

    func testUnsupportedSegaHeaders() {
        XCTAssertNil(ConsoleSystem.detect(header: megaDriveROM("SEGA 32X        "), fileExtension: "bin"))
        XCTAssertNil(ConsoleSystem.detect(header: megaDriveROM("SEGA PICO       "), fileExtension: "bin"))
    }

    func testMasterSystemAndGameGearByRegionNibble() {
        XCTAssertEqual(ConsoleSystem.detect(header: masterSystemROM(region: 3), fileExtension: "bin"), .masterSystem)
        XCTAssertEqual(ConsoleSystem.detect(header: masterSystemROM(region: 4), fileExtension: "bin"), .masterSystem)
        XCTAssertEqual(ConsoleSystem.detect(header: masterSystemROM(region: 5), fileExtension: "bin"), .gameGear)
        XCTAssertEqual(ConsoleSystem.detect(header: masterSystemROM(region: 6), fileExtension: "bin"), .gameGear)
        XCTAssertEqual(ConsoleSystem.detect(header: masterSystemROM(region: 7), fileExtension: "bin"), .gameGear)
        XCTAssertEqual(ConsoleSystem.detect(header: masterSystemROM(region: 4, headerAt: 0x3FF0), fileExtension: "bin"), .masterSystem)
    }

    func testHeaderBeatsExtension() {
        XCTAssertEqual(ConsoleSystem.detect(header: masterSystemROM(region: 6), fileExtension: "sms"), .gameGear)
    }

    func testExtensionFallbackWithoutHeader() {
        let blank = Data(count: 0x400)
        XCTAssertEqual(ConsoleSystem.detect(header: blank, fileExtension: "SMD"), .megaDrive)
        XCTAssertEqual(ConsoleSystem.detect(header: blank, fileExtension: "gen"), .megaDrive)
        XCTAssertEqual(ConsoleSystem.detect(header: blank, fileExtension: "sms"), .masterSystem)
        XCTAssertEqual(ConsoleSystem.detect(header: blank, fileExtension: "gg"), .gameGear)
        XCTAssertEqual(ConsoleSystem.detect(header: blank, fileExtension: "sg"), .sg1000)
    }

    func testUnknownBinStaysUnknown() {
        XCTAssertNil(ConsoleSystem.detect(header: Data(count: 0x400), fileExtension: "bin"))
        XCTAssertNil(ConsoleSystem.detect(header: Data(), fileExtension: "bin"))
    }
}
