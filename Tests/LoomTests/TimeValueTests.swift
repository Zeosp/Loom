import XCTest
@testable import LoomCore

final class TimeValueTests: XCTestCase {
    func testTheRecordRoundTripsWithAndWithoutSeconds() {
        let plain = LoomTimeValue(hours: 9, minutes: 5)
        XCTAssertEqual(plain.value, .record(["hours": .int(9), "minutes": .int(5), "seconds": .null]))
        XCTAssertEqual(LoomTimeValue(plain.value), plain)
        let precise = LoomTimeValue(hours: 1, minutes: 2, seconds: 3)
        XCTAssertEqual(precise.value, .record(["hours": .int(1), "minutes": .int(2), "seconds": .int(3)]))
        XCTAssertEqual(LoomTimeValue(precise.value), precise)
        XCTAssertEqual(LoomTimeValue(.record(["hours": .int(7)])), LoomTimeValue(hours: 7, minutes: 0))
        XCTAssertEqual(LoomTimeValue(.null), LoomTimeValue(hours: 0, minutes: 0))
    }

    func testFieldsAndTheirText() {
        XCTAssertEqual(LoomTimeValue(hours: 9, minutes: 5).fields, [9, 5])
        XCTAssertEqual(LoomTimeValue(hours: 9, minutes: 5, seconds: 30).fields, [9, 5, 30])
        XCTAssertEqual(LoomTimeValue(hours: 9, minutes: 5).text, "09:05")
        XCTAssertEqual(LoomTimeValue(hours: 23, minutes: 59, seconds: 7).text, "23:59:07")
        XCTAssertNil(LoomTimeValue(hours: 9, minutes: 5).field(at: 2))
        XCTAssertNil(LoomTimeValue(hours: 9, minutes: 5).field(at: 3))
        XCTAssertEqual(LoomTimeValue(hours: 9, minutes: 5).setting(1, 40), LoomTimeValue(hours: 9, minutes: 40))
        XCTAssertEqual(LoomTimeValue(hours: 9, minutes: 5).setting(2, 8), LoomTimeValue(hours: 9, minutes: 5, seconds: 8))
        XCTAssertEqual([0, 1, 2].map(LoomTimeValue.maximum), [23, 59, 59])
    }

    func testNeighboursWrapAroundTheFields() {
        let plain = LoomTimeValue(hours: 1, minutes: 2), precise = LoomTimeValue(hours: 1, minutes: 2, seconds: 3)
        XCTAssertEqual([nil, 0, 1].map { plain.neighbor(of: $0, right: true) }, [1, 1, 0])
        XCTAssertEqual([nil, 0, 1].map { plain.neighbor(of: $0, right: false) }, [1, 1, 0])
        XCTAssertEqual([0, 1, 2].map { precise.neighbor(of: $0, right: true) }, [1, 2, 0])
        XCTAssertEqual([0, 1, 2].map { precise.neighbor(of: $0, right: false) }, [2, 0, 1])
    }

    func testDigitsReplaceThenJoinThenStay() throws {
        let time = LoomTimeValue(hours: 9, minutes: 5)
        let first = try XCTUnwrap(time.typing(1, into: 0, restarting: true))
        XCTAssertEqual(first.time, LoomTimeValue(hours: 1, minutes: 5))
        XCTAssertFalse(first.joined)
        let second = try XCTUnwrap(first.time.typing(7, into: 0, restarting: false))
        XCTAssertEqual(second.time, LoomTimeValue(hours: 17, minutes: 5))
        XCTAssertTrue(second.joined)
        let capped = try XCTUnwrap(LoomTimeValue(hours: 2, minutes: 5).typing(9, into: 0, restarting: false))
        XCTAssertEqual(capped.time, LoomTimeValue(hours: 23, minutes: 5))
        XCTAssertTrue(capped.joined)
        let minutes = try XCTUnwrap(LoomTimeValue(hours: 2, minutes: 5).typing(9, into: 1, restarting: false))
        XCTAssertEqual(minutes.time, LoomTimeValue(hours: 2, minutes: 59))
        let zero = try XCTUnwrap(LoomTimeValue(hours: 0, minutes: 5).typing(4, into: 0, restarting: false))
        XCTAssertEqual(zero.time, LoomTimeValue(hours: 4, minutes: 5))
        XCTAssertFalse(zero.joined)
        let ten = try XCTUnwrap(LoomTimeValue(hours: 10, minutes: 5).typing(6, into: 0, restarting: false))
        XCTAssertEqual(ten.time, LoomTimeValue(hours: 6, minutes: 5))
        XCTAssertFalse(ten.joined)
        let restarted = try XCTUnwrap(LoomTimeValue(hours: 1, minutes: 5).typing(8, into: 0, restarting: true))
        XCTAssertEqual(restarted.time, LoomTimeValue(hours: 8, minutes: 5))
        XCTAssertFalse(restarted.joined)
    }

    func testTypingIntoAMissingFieldDoesNothing() {
        XCTAssertNil(LoomTimeValue(hours: 1, minutes: 2).typing(3, into: 2, restarting: true))
    }

    func testTwoFieldsSitAtTheRightAndSecondsCentreTheMinutes() {
        let field = CGSize(width: 22, height: 20), separator = CGSize(width: 4, height: 16)
        let two = LoomTimeGeometry(CGSize(width: 120, height: 30)).frames(fields: [field, field], separator: separator)
        XCTAssertEqual(two.fields, [CGRect(x: 37, y: 5, width: 22, height: 20), CGRect(x: 68, y: 5, width: 22, height: 20)])
        XCTAssertEqual(two.separators, [CGRect(x: 62, y: 7, width: 4, height: 16), CGRect(x: 93, y: 7, width: 4, height: 16)])
        let three = LoomTimeGeometry(CGSize(width: 120, height: 30)).frames(fields: [field, field, field], separator: separator)
        XCTAssertEqual(three.fields, [CGRect(x: 18, y: 5, width: 22, height: 20), CGRect(x: 49, y: 5, width: 22, height: 20), CGRect(x: 80, y: 5, width: 22, height: 20)])
        XCTAssertEqual(three.separators, [CGRect(x: 43, y: 7, width: 4, height: 16), CGRect(x: 74, y: 7, width: 4, height: 16)])
    }

    func testTooFewFieldsHaveNoFrames() {
        let frames = LoomTimeGeometry(CGSize(width: 120, height: 30)).frames(fields: [CGSize(width: 22, height: 20)], separator: CGSize(width: 4, height: 16))
        XCTAssertEqual(frames.fields, [])
        XCTAssertEqual(frames.separators, [])
    }
}
