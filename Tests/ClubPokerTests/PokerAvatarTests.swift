import XCTest
@testable import ClubPokerCore

final class PokerAvatarTests: XCTestCase {

    func testCatalogHas16UniquePresets() {
        XCTAssertEqual(16, PokerAvatarCatalog.presets.count)
        let ids = Set(PokerAvatarCatalog.presets.map(\.id))
        XCTAssertEqual(16, ids.count)
        XCTAssertTrue(PokerAvatarCatalog.presets.allSatisfy {
            !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !$0.glyph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        })
    }

    func testFindResolvesPresetCaseInsensitively() {
        let shark = PokerAvatarCatalog.find("SHARK")
        XCTAssertNotNil(shark)
        XCTAssertEqual("shark", shark?.id)
        XCTAssertEqual("Shark", shark?.label)

        let trimmed = PokerAvatarCatalog.find("  high_roller  ")
        XCTAssertNotNil(trimmed)
        XCTAssertEqual("high_roller", trimmed?.id)
    }

    func testFindReturnsNullForBlankOrUnknownIds() {
        XCTAssertNil(PokerAvatarCatalog.find(nil))
        XCTAssertNil(PokerAvatarCatalog.find(""))
        XCTAssertNil(PokerAvatarCatalog.find("   "))
        XCTAssertNil(PokerAvatarCatalog.find("unknown_avatar"))
    }
}
