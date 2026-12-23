import LoomCore
import XCTest

final class SwipeOptionsTests: XCTestCase {
    private func option(_ fields: [String: Value]) -> Value { .record(LoomRecord(fields)) }

    private func ink(_ color: ColorRef?, _ fallback: String) -> String { color == nil ? fallback : "own" }

    func testAnOptionFallsBackToItsIdAndDefaultColors() {
        let plain = LoomSwipeChoice(option(["id": "pin"]), ink: ink)
        XCTAssertEqual([plain?.title, plain?.group, plain?.color, plain?.iconColor, plain?.textColor], ["pin", "pin", "accent", "white", "secondary"])
        let full = LoomSwipeChoice(option(["id": "a", "title": "Archive", "color": "red", "animationGroup": "g", "closeOnUpdate": .bool(true)]), ink: ink)
        XCTAssertEqual([full?.title, full?.group, full?.color], ["Archive", "g", "own"])
        XCTAssertEqual(full?.delivery, .awaitUpdate)
        XCTAssertEqual(LoomSwipeChoice(option(["fill": .bool(true), "closeOnUpdate": .bool(true)]), ink: ink)?.delivery, .fill)
        XCTAssertEqual(plain?.delivery, .close)
        XCTAssertNil(LoomSwipeChoice(.string("pin"), ink: ink))
    }

    func testSidesFollowTheLayoutDirection() {
        let lists = LoomSwipeOptionLists(LoomRecord(["leading": .list([option(["id": "pin"])]), "trailing": .list([option(["id": "archive"]), option(["id": "delete"])])]))
        func ids(_ direction: CGFloat, _ rightToLeft: Bool) -> [String] { lists.options(direction: direction, rightToLeft: rightToLeft, ink: ink).map(\.id) }
        XCTAssertEqual(ids(1, false), ["pin"])
        XCTAssertEqual(ids(-1, false), ["archive", "delete"])
        XCTAssertEqual(ids(-1, true), ["pin"])
        XCTAssertEqual(ids(1, true), ["delete", "archive"])
        let options = lists.options(direction: -1, rightToLeft: false, ink: ink)
        XCTAssertEqual(LoomSwipeChoice.primary(options, direction: -1)?.id, "delete")
        XCTAssertEqual(LoomSwipeChoice.primary(options, direction: 1)?.id, "archive")
        XCTAssertFalse(LoomSwipeChoice.haveSameStructure(options, Array(options.reversed())))
        XCTAssertFalse(LoomSwipeChoice.haveSameStructure(options, Array(options.prefix(1))))
        XCTAssertTrue(LoomSwipeChoice.haveSameStructure(options, options))
    }

    func testAnEdgeLimitsWhereASwipeStarts() {
        let edged = LoomSwipeSpec(LoomRecord(["edge": .int(20)]))
        XCTAssertEqual([10, 20, 21, 379, 380].map { edged.edgeClaims(x: $0, width: 400) }, [true, true, false, false, true])
        XCTAssertTrue(LoomSwipeSpec(LoomRecord(["edge": .int(0)])).edgeClaims(x: 200, width: 400))
        XCTAssertTrue(LoomSwipeSpec(LoomRecord([:])).edgeClaims(x: 200, width: 400))
    }

    func testADragNeedsAnAllowedSideAndActionsNeedAnOption() {
        let drag = LoomSwipeSpec(LoomRecord(["drag": .bool(true), "leading": .bool(true)]))
        XCTAssertTrue(drag.offersSwipe)
        XCTAssertTrue(drag.allowsDrag(direction: 1, rightToLeft: false))
        XCTAssertFalse(drag.allowsDrag(direction: -1, rightToLeft: false))
        XCTAssertTrue(drag.allowsDrag(direction: -1, rightToLeft: true))
        XCTAssertFalse(LoomSwipeSpec(LoomRecord(["leading": .bool(true)])).offersSwipe)
        XCTAssertFalse(LoomSwipeSpec(LoomRecord(["leading": .list([])])).offersSwipe)
        XCTAssertTrue(LoomSwipeSpec(LoomRecord(["trailing": .list([option(["id": "a"])])])).offersSwipe)
        XCTAssertNil(LoomSwipeSpec(Value.null))
    }

    func testADragReportIsSignedAndClamped() {
        func fields(_ translation: CGFloat, width: CGFloat, rightToLeft: Bool) -> [Double?] {
            guard case let .record(record) = LoomSwipeSpec.dragReport(phase: "changed", translation: translation, velocity: 10, width: width, rightToLeft: rightToLeft) else { return [] }
            return ["progress", "translation", "velocity"].map { record[$0]?.asDouble }
        }
        XCTAssertEqual(fields(-100, width: 400, rightToLeft: false), [-0.25, -100, 10])
        XCTAssertEqual(fields(-100, width: 400, rightToLeft: true), [0.25, 100, -10])
        XCTAssertEqual(fields(900, width: 400, rightToLeft: false), [1, 900, 10])
        XCTAssertEqual(fields(900, width: 0, rightToLeft: false), [0, 900, 10])
    }

    func testVelocityUsesOnlyRecentSamples() {
        var samples = LoomSwipeSamples()
        XCTAssertNil(samples.lastInterval)
        samples.add(0, at: 0)
        samples.add(500, at: 0.05)
        samples.add(520, at: 0.13)
        XCTAssertEqual(samples.velocity(at: 0.13), 250, accuracy: 0.001)
        XCTAssertEqual(samples.lastInterval ?? 0, 0.08, accuracy: 0.0001)
        XCTAssertEqual(samples.velocity(at: 0.3), 0)
        samples.removeAll()
        samples.add(0, at: 1)
        samples.add(9, at: 1.004)
        XCTAssertEqual(samples.velocity(at: 1.004), 0)
        XCTAssertEqual(samples.translation, 9)
    }

    func testMotionCatchesUpAndReopensForNewParameters() {
        var motion = LoomSwipeMotion()
        motion.configure(LoomSwipeParameters(width: 400, count: 2))
        XCTAssertFalse(motion.isMoving)
        motion.settle(to: motion.parameters.openDistance, velocity: 0, animated: true)
        motion.advance(from: 0, to: 0.05)
        XCTAssertTrue(motion.isMoving)
        motion.advance(from: 0.05, to: 10)
        XCTAssertEqual(motion.state, .open)
        let wider = LoomSwipeParameters(width: 400, buttonWidth: 80, count: 2)
        motion.reconfigure(wider, animated: false)
        XCTAssertEqual(motion.body.value, wider.openDistance)
        motion.fill(width: 400, animated: false)
        XCTAssertEqual(motion.state, .filling)
        XCTAssertEqual(motion.body.value, 474)
        motion.reconfigure(wider, animated: false)
        XCTAssertEqual(motion.body.value, 474)
    }
}
