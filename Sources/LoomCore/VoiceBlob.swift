import Foundation

public struct VoiceBlobConfig: Equatable {
    public let minScale: CGFloat
    public let maxScale: CGFloat
    public let minSpeed: CGFloat
    public let maxSpeed: CGFloat
    public let minRandomness: CGFloat
    public let maxRandomness: CGFloat
    public let isCircle: Bool

    public static func small(_ r: (CGFloat, CGFloat)) -> VoiceBlobConfig {
        VoiceBlobConfig(minScale: r.0, maxScale: r.1, minSpeed: 0.2, maxSpeed: 0.6, minRandomness: 0.1, maxRandomness: 0.5, isCircle: true)
    }

    public static func wave(_ r: (CGFloat, CGFloat)) -> VoiceBlobConfig {
        VoiceBlobConfig(minScale: r.0, maxScale: r.1, minSpeed: 1.5, maxSpeed: 7, minRandomness: 1, maxRandomness: 1, isCircle: false)
    }

    public static func ranges(_ v: Value) -> [(CGFloat, CGFloat)] {
        let fallback: [(CGFloat, CGFloat)] = [(0, 0), (0.7, 0.8), (0.8, 0.9)]
        guard let list = v.asList, list.count == 3 else { return fallback }
        return list.enumerated().map { i, r in
            let pair = r.asList ?? []
            let a = pair.first?.asDouble.map { CGFloat($0) }
            let b = pair.dropFirst().first?.asDouble.map { CGFloat($0) }
            return (a ?? fallback[i].0, b ?? a ?? fallback[i].1)
        }
    }

    public var isVisible: Bool { maxScale > 0 || minScale > 0 }

    public func scale(_ level: CGFloat) -> CGFloat { minScale + (maxScale - minScale) * level }

    public func randomness(_ level: CGFloat) -> CGFloat { minRandomness + (maxRandomness - minRandomness) * level }

    public func duration(_ level: CGFloat) -> Double { Double(1 / (minSpeed + (maxSpeed - minSpeed) * level)) }
}

public struct VoiceBlobRandom {
    private var state: UInt64

    public init(seed: UInt64) { state = seed | 1 }

    public mutating func next(_ n: UInt32) -> UInt32 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return UInt32(truncatingIfNeeded: (state &* 2685821657736338717) >> 32) % n
    }
}

public enum VoiceBlobGeometry {
    public static let pointsCount = 8
    public static let decay: CGFloat = 0.9
    public static let smoothness: CGFloat = {
        let angle = (CGFloat.pi * 2) / CGFloat(pointsCount)
        return ((4 / 3) * tan(angle / 4)) / sin(angle / 2) / 2
    }()

    public static func points(randomness: CGFloat, size: CGSize, random: inout VoiceBlobRandom) -> [CGPoint] {
        let angle = (CGFloat.pi * 2) / CGFloat(pointsCount)
        let rangeStart: CGFloat = 1 / (1 + randomness / 10)
        let startAngle = angle * CGFloat(random.next(100)) / 100
        return (0 ..< pointsCount).map { i in
            let offset = (rangeStart + CGFloat(random.next(1000)) / 1000 * (1 - rangeStart)) / 2
            let angleRandomness: CGFloat = angle * 0.1
            let randAngle = angle + angle * ((angleRandomness * CGFloat(random.next(100)) / 100) - angleRandomness * 0.5)
            let x = sin(startAngle + CGFloat(i) * randAngle)
            let y = cos(startAngle + CGFloat(i) * randAngle)
            return CGPoint(x: x * offset * size.width, y: y * offset * size.height)
        }
    }

    public static func lerp(_ a: [CGPoint], _ b: [CGPoint], _ t: CGFloat) -> [CGPoint] {
        zip(a, b).map { CGPoint(x: $0.x + ($1.x - $0.x) * t, y: $0.y + ($1.y - $0.y) * t) }
    }

    public static func smoothed(_ value: CGFloat, _ target: CGFloat, after seconds: Double) -> CGFloat {
        let k = CGFloat(pow(Double(decay), max(0, seconds) * 60))
        return value * k + target * (1 - k)
    }

    public static func bezier(_ points: [CGPoint]) -> [CGPoint] {
        let n = points.count
        guard n > 0 else { return [] }
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)) }
        var handles: [(inC: CGPoint, outC: CGPoint)] = []
        handles.reserveCapacity(n)
        for i in 0 ..< n {
            let prev = points[i - 1 >= 0 ? i - 1 : n + i - 1]
            let curr = points[i]
            let next = points[(i + 1) % n]
            let raw = atan2(-next.y + prev.y, next.x - prev.x)
            let angle = raw < 0 ? abs(raw) : 2 * .pi - raw
            let inLength = smoothness * distance(curr, prev)
            let outLength = smoothness * distance(curr, next)
            let inAngle = angle + .pi
            handles.append((CGPoint(x: curr.x + inLength * cos(inAngle), y: curr.y + inLength * sin(inAngle)), CGPoint(x: curr.x + outLength * cos(angle), y: curr.y + outLength * sin(angle))))
        }
        var curve = [points[0]]
        curve.reserveCapacity(3 * n + 1)
        for i in 0 ..< n {
            let next = (i + 1) % n
            curve.append(handles[i].outC)
            curve.append(handles[next].inC)
            curve.append(points[next])
        }
        return curve
    }

    public static func easeOut(_ x: Double) -> Double {
        let p1x = 0.0, p2x = 0.58
        let cx = 3 * p1x, bx = 3 * (p2x - p1x) - cx, ax = 1 - cx - bx
        let cy = 0.0, by = 3.0 - cy, ay = 1 - cy - by
        func sx(_ t: Double) -> Double { ((ax * t + bx) * t + cx) * t }
        func dx(_ t: Double) -> Double { (3 * ax * t + 2 * bx) * t + cx }
        var t = x
        for _ in 0 ..< 8 {
            let e = sx(t) - x
            if abs(e) < 1e-7 { break }
            let d = dx(t)
            if abs(d) < 1e-6 { break }
            t -= e / d
        }
        if abs(sx(t) - x) > 1e-5 {
            var lo = 0.0, hi = 1.0
            t = x
            for _ in 0 ..< 40 {
                let v = sx(t)
                if abs(v - x) < 1e-7 { break }
                if v < x { lo = t } else { hi = t }
                t = (lo + hi) / 2
            }
        }
        return ((ay * t + by) * t + cy) * t
    }
}
