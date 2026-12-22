import XCTest
@testable import LoomCore

final class VoiceBlobTests: XCTestCase {
    func testRangesFallBackToTheDefaultsAndKeepGivenPairs() {
        XCTAssertEqual(VoiceBlobConfig.ranges(.null).map { [$0.0, $0.1] }, [[0, 0], [0.7, 0.8], [0.8, 0.9]])
        let given = Value.list([.list([.double(0.5), .double(0.6)]), .list([.double(0.3)]), .list([])])
        XCTAssertEqual(VoiceBlobConfig.ranges(given).map { [$0.0, $0.1] }, [[0.5, 0.6], [0.3, 0.3], [0.8, 0.9]])
    }

    func testConfigInterpolatesScaleRandomnessAndDuration() {
        let wave = VoiceBlobConfig.wave((0.8, 0.9)), small = VoiceBlobConfig.small((0, 0))
        XCTAssertEqual(wave.scale(0), 0.8, accuracy: 1e-9)
        XCTAssertEqual(wave.scale(0.5), 0.85, accuracy: 1e-9)
        XCTAssertEqual(wave.duration(0), 1 / 1.5, accuracy: 1e-9)
        XCTAssertEqual(wave.duration(1), 1 / 7, accuracy: 1e-9)
        XCTAssertEqual(small.randomness(1), 0.5, accuracy: 1e-9)
        XCTAssertTrue(wave.isCircle == false && small.isCircle)
        XCTAssertFalse(small.isVisible)
        XCTAssertTrue(wave.isVisible)
    }

    func testSeedRepeatsTheSamePoints() {
        var a = VoiceBlobRandom(seed: 7), b = VoiceBlobRandom(seed: 7), c = VoiceBlobRandom(seed: 8)
        let size = CGSize(width: 40, height: 40)
        let first = VoiceBlobGeometry.points(randomness: 1, size: size, random: &a)
        XCTAssertEqual(first, VoiceBlobGeometry.points(randomness: 1, size: size, random: &b))
        XCTAssertNotEqual(first, VoiceBlobGeometry.points(randomness: 1, size: size, random: &c))
        XCTAssertEqual(first.count, VoiceBlobGeometry.pointsCount)
        for p in first { XCTAssertLessThanOrEqual((p.x * p.x + p.y * p.y).squareRoot(), 20.0001) }
    }

    func testBezierClosesThroughEveryPoint() {
        var random = VoiceBlobRandom(seed: 3)
        let points = VoiceBlobGeometry.points(randomness: 1, size: CGSize(width: 10, height: 10), random: &random)
        let curve = VoiceBlobGeometry.bezier(points)
        XCTAssertEqual(curve.count, 3 * points.count + 1)
        XCTAssertEqual(curve.first, curve.last)
        for (i, p) in points.enumerated() { XCTAssertEqual(curve[3 * i], p) }
        XCTAssertEqual(VoiceBlobGeometry.bezier([]), [])
    }

    func testBezierFollowsACircle() {
        let n = VoiceBlobGeometry.pointsCount
        let points = (0 ..< n).map { CGPoint(x: sin(CGFloat($0) * 2 * .pi / CGFloat(n)), y: cos(CGFloat($0) * 2 * .pi / CGFloat(n))) }
        let curve = VoiceBlobGeometry.bezier(points)
        for i in 0 ..< n {
            let a = curve[3 * i], b = curve[3 * i + 1], c = curve[3 * i + 2], d = curve[3 * i + 3]
            let mid = CGPoint(x: (a.x + 3 * b.x + 3 * c.x + d.x) / 8, y: (a.y + 3 * b.y + 3 * c.y + d.y) / 8)
            XCTAssertEqual((mid.x * mid.x + mid.y * mid.y).squareRoot(), 1, accuracy: 0.001)
        }
    }

    func testEaseOutRisesFastAndIsMonotone() {
        XCTAssertEqual(VoiceBlobGeometry.easeOut(0), 0, accuracy: 1e-6)
        XCTAssertEqual(VoiceBlobGeometry.easeOut(1), 1, accuracy: 1e-6)
        XCTAssertGreaterThan(VoiceBlobGeometry.easeOut(0.5), 0.6)
        let samples = (0 ... 20).map { VoiceBlobGeometry.easeOut(Double($0) / 20) }
        XCTAssertEqual(samples, samples.sorted())
    }

    func testLevelDecaysByATenthOfTheGapPerSixtiethOfASecond() {
        XCTAssertEqual(VoiceBlobGeometry.smoothed(0, 1, after: 1 / 60), 0.1, accuracy: 1e-9)
        XCTAssertEqual(VoiceBlobGeometry.smoothed(0.4, 1, after: 0), 0.4, accuracy: 1e-9)
        XCTAssertEqual(VoiceBlobGeometry.smoothed(0.4, 1, after: -3), 0.4, accuracy: 1e-9)
        XCTAssertEqual(VoiceBlobGeometry.smoothed(0, 1, after: 10), 1, accuracy: 1e-6)
    }
}
