@testable import LoomDesktop
import LoomCore
import XCTest

final class VoiceBlobTests: XCTestCase {
    private func input(blobs: Value = .null, level: Double = 0, animated: Bool = true) -> VoiceBlobInput {
        VoiceBlobInput(blobs: blobs, level: level, maxLevel: 1, animated: animated, size: CGSize(width: 40, height: 40))
    }

    private func ranges(_ small: [Double], _ medium: [Double], _ big: [Double]) -> Value {
        Value.list([small, medium, big].map { Value.list($0.map { Value.double($0) }) })
    }

    func testAPausedBlobAtRestAsksForNoFrames() {
        let state = VoiceBlobState(seed: 1)
        state.sync(input(animated: false), now: 0)
        XCTAssertFalse(state.moves(0))
        XCTAssertFalse(state.moves(30))
    }

    func testAnimatedWavesKeepAskingForFrames() {
        let state = VoiceBlobState(seed: 1)
        for now in stride(from: 0.0, through: 20, by: 0.5) {
            state.sync(input(), now: now)
            XCTAssertTrue(state.moves(now))
        }
    }

    func testPausingSettlesAfterTheSpringBack() {
        let state = VoiceBlobState(seed: 1)
        state.sync(input(), now: 0)
        state.sync(input(animated: false), now: 2)
        XCTAssertTrue(state.moves(2.3))
        state.sync(input(animated: false), now: 2.7)
        XCTAssertFalse(state.moves(2.7))
    }

    func testACircleAloneMovesOnlyWhileItsLevelSettles() {
        let state = VoiceBlobState(seed: 1), blobs = ranges([0.7, 0.8], [0, 0], [0, 0])
        state.sync(input(blobs: blobs), now: 0)
        XCTAssertFalse(state.moves(0))
        state.sync(input(blobs: blobs, level: 1), now: 1)
        XCTAssertTrue(state.moves(1))
        XCTAssertTrue(state.moves(1.5))
        XCTAssertFalse(state.moves(3))
        XCTAssertEqual(state.shown(3), 1)
    }

    func testHiddenBlobsNeverMove() {
        let state = VoiceBlobState(seed: 1), blobs = ranges([0, 0], [0, 0], [0, 0])
        state.sync(input(blobs: blobs, level: 1), now: 0)
        XCTAssertFalse(state.moves(0))
    }

    func testLevelIsRelativeToMaxAndClamped() {
        let state = VoiceBlobState(seed: 1)
        var half = input(level: 0.15)
        half.maxLevel = 0.3
        state.sync(half, now: 0)
        XCTAssertEqual(state.shown(20), 0.5, accuracy: 1e-9)
        half.level = 3
        state.sync(half, now: 20)
        XCTAssertEqual(state.shown(40), 1, accuracy: 1e-9)
    }

    func testAMorphCycleChainsIntoTheNextOne() {
        var random = VoiceBlobRandom(seed: 5)
        var blob = VoiceBlob(config: .wave((0.7, 0.8)))
        let size = CGSize(width: 40, height: 40)
        blob.start(0, size, &random)
        let target = blob.to, duration = blob.cycle?.duration ?? 0
        blob.advance(duration / 2, size, &random)
        XCTAssertEqual(blob.to, target)
        blob.advance(duration + 0.01, size, &random)
        XCTAssertEqual(blob.from, target)
        XCTAssertNotEqual(blob.to, target)
        XCTAssertEqual(blob.cycle?.begin ?? 0, duration, accuracy: 1e-9)
    }

    func testALongGapDoesNotReplayEveryMissedCycle() {
        var random = VoiceBlobRandom(seed: 5)
        var blob = VoiceBlob(config: .wave((0.7, 0.8)))
        blob.start(0, CGSize(width: 40, height: 40), &random)
        blob.advance(1e9, CGSize(width: 40, height: 40), &random)
        XCTAssertEqual(blob.cycle?.begin ?? 0, 1e9, accuracy: 1e-3)
    }

    func testStoppingFreezesTheCurrentShape() {
        var random = VoiceBlobRandom(seed: 5)
        var blob = VoiceBlob(config: .wave((0.7, 0.8)))
        blob.start(0, CGSize(width: 40, height: 40), &random)
        let middle = blob.points((blob.cycle?.duration ?? 0) / 2)
        blob.stop((blob.cycle?.duration ?? 0) / 2)
        XCTAssertEqual(blob.points(100), middle)
        XCTAssertFalse(blob.running)
    }

    func testBounceOvershootsAndBothSpringsEndAtTheirTarget() {
        let bounce = (0 ... 60).map { VoiceBlobSpring.bounce.progress(Double($0) / 100) }
        XCTAssertEqual(bounce.first ?? 1, 0, accuracy: 1e-9)
        XCTAssertGreaterThan(bounce.max() ?? 0, 1.05)
        XCTAssertEqual(bounce.last ?? 0, 1, accuracy: 0.01)
        let release = (0 ... 60).map { VoiceBlobSpring.release.progress(Double($0) / 100) }
        XCTAssertLessThanOrEqual(release.max() ?? 2, 1.0001)
        XCTAssertEqual(release.last ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(release, release.sorted())
    }
}
