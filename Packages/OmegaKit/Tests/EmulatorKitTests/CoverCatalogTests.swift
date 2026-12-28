import XCTest
@testable import EmulatorKit

final class CoverCatalogTests: XCTestCase {
    private let catalog = CoverCatalog(names: [
        "Aladdin (Europe)", "Aladdin (USA)", "Aladdin (USA) (Beta)", "ToeJam _ Earl (World)",
        "Adventures of Batman _ Robin, The (USA)", "Bare Knuckle - Ikari no Tekken ~ Streets of Rage (World)",
        "Sonic The Hedgehog (USA, Europe)", "Sonic The Hedgehog 2 (World)",
    ])

    func testMatching() {
        XCTAssertEqual(catalog.match("Aladdin (Europe)"), "Aladdin (Europe)")
        XCTAssertEqual(catalog.match("Aladdin"), "Aladdin (USA)")
        XCTAssertEqual(catalog.match("Aladdin (Europe) (Rev A)"), "Aladdin (Europe)")
        XCTAssertEqual(catalog.match("ToeJam & Earl"), "ToeJam _ Earl (World)")
        XCTAssertEqual(catalog.match("The Adventures of Batman and Robin"), "Adventures of Batman _ Robin, The (USA)")
        XCTAssertEqual(catalog.match("Streets of Rage (USA)"), "Bare Knuckle - Ikari no Tekken ~ Streets of Rage (World)")
        XCTAssertEqual(catalog.match("Sonic the Hedgehog"), "Sonic The Hedgehog (USA, Europe)")
        XCTAssertNil(catalog.match("Sonic The Hedgehog 3"))
        XCTAssertNil(catalog.match("(USA)"))
    }

    func testListing() {
        let html = #"<a href="../">../</a><a href="Aladdin%20%28USA%29.png">x</a><a href="readme.txt">y</a>"#
        XCTAssertEqual(CoverCatalog(listing: html).match("Aladdin"), "Aladdin (USA)")
        XCTAssertTrue(CoverCatalog(listing: "<html>error</html>").isEmpty)
    }

    func testDisplayTitle() {
        XCTAssertEqual(CoverCatalog.displayTitle("Bare Knuckle - Ikari no Tekken ~ Streets of Rage (World) (Rev A)"), "Streets of Rage")
        XCTAssertEqual(CoverCatalog.displayTitle("Adventures of Batman & Robin, The (USA)"), "The Adventures of Batman & Robin")
        XCTAssertEqual(CoverCatalog.displayTitle("Gleylancer (Japan) [T-En]"), "Gleylancer")
        XCTAssertEqual(CoverCatalog.displayTitle("(USA)"), "(USA)")
    }
}
