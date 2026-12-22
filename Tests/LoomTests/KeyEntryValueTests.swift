import XCTest
@testable import LoomCore

final class KeyEntryValueTests: XCTestCase {
    func testTheSelectionReadsTwoEndsInEitherOrder() {
        XCTAssertEqual(LoomKeyEntryValue.selection(.list([.int(1), .int(3)])), 1..<3)
        XCTAssertEqual(LoomKeyEntryValue.selection(.list([.int(3), .int(1)])), 1..<3)
        XCTAssertEqual(LoomKeyEntryValue.selection(.list([.int(2), .int(2)])), 2..<2)
        XCTAssertEqual(LoomKeyEntryValue.selection(.list([.int(2)])), 2..<2)
        XCTAssertEqual(LoomKeyEntryValue.selection(.list([.int(2), .string("x")])), 2..<2)
    }

    func testAnythingElseIsACaretAtTheStart() {
        XCTAssertEqual(LoomKeyEntryValue.selection(.null), 0..<0)
        XCTAssertEqual(LoomKeyEntryValue.selection(.int(4)), 0..<0)
        XCTAssertEqual(LoomKeyEntryValue.selection(.list([])), 0..<0)
        XCTAssertEqual(LoomKeyEntryValue.selection(.list([.string("a"), .int(2)])), 0..<0)
    }

    func testTheSelectionStaysInsideTheText() {
        XCTAssertEqual(LoomKeyEntryValue(text: "12.5", selection: -3..<2).selection, 0..<2)
        XCTAssertEqual(LoomKeyEntryValue(text: "12.5", selection: 2..<40).selection, 2..<4)
        XCTAssertEqual(LoomKeyEntryValue(text: "12.5", selection: 9..<40).selection, 4..<4)
        XCTAssertEqual(LoomKeyEntryValue(text: "", selection: 1..<2).selection, 0..<0)
        XCTAssertEqual(LoomKeyEntryValue(text: "12.5", markers: .list([.int(5), .int(-1)])).selection, 0..<4)
    }

    func testTheSelectedTextCountsCharacters() {
        XCTAssertEqual(LoomKeyEntryValue(text: "1234.5", selection: 1..<3).selected, "23")
        XCTAssertEqual(LoomKeyEntryValue(text: "1234.5", selection: 2..<2).selected, "")
        XCTAssertEqual(LoomKeyEntryValue(text: "a\u{1F468}\u{200D}\u{1F469}b", selection: 1..<2).selected, "\u{1F468}\u{200D}\u{1F469}")
        XCTAssertEqual(LoomKeyEntryValue(text: "1234.5", markers: .list([.int(0), .int(99)])).selected, "1234.5")
    }
}
