import CLoomHost
import Foundation
import LoomCore

struct VoiceBlobInput {
    var blobs: Value
    var level: Double
    var maxLevel: Double
    var animated: Bool
    var size: CGSize
}

struct VoiceBlobSpring {
    static let playback = 0.6
    static let bounce = VoiceBlobSpring(mass: 5, stiffness: 900, damping: 88)
    static let release = VoiceBlobSpring(mass: 3, stiffness: 1000, damping: 500, duration: 0.5)

    let duration: Double
    private let omega: Double, ratio: Double

    init(mass: Double, stiffness: Double, damping: Double, duration: Double? = nil) {
        omega = (stiffness / mass).squareRoot()
        ratio = damping / (2 * (stiffness * mass).squareRoot())
        self.duration = duration ?? log(1000) / (ratio * omega)
    }

    func progress(_ elapsed: Double) -> Double { value(max(0, min(1, elapsed / Self.playback)) * duration) / value(duration) }

    private func value(_ t: Double) -> Double {
        guard ratio < 1 else {
            let r = omega * (ratio * ratio - 1).squareRoot(), s1 = -ratio * omega + r, s2 = -ratio * omega - r
            return 1 - (s2 * exp(s1 * t) - s1 * exp(s2 * t)) / (s2 - s1)
        }
        let d = omega * (1 - ratio * ratio).squareRoot()
        return 1 - exp(-ratio * omega * t) * (cos(d * t) + ratio * omega / d * sin(d * t))
    }
}

struct VoiceBlob {
    let config: VoiceBlobConfig
    var speedLevel: CGFloat = 0
    var from: [CGPoint]?
    var to: [CGPoint]?
    var cycle: (begin: Double, duration: Double)?
    var running = false

    func points(_ now: Double) -> [CGPoint]? {
        guard let from else { return nil }
        guard let to, let cycle else { return from }
        return VoiceBlobGeometry.lerp(from, to, CGFloat(VoiceBlobGeometry.easeOut(max(0, min(1, (now - cycle.begin) / cycle.duration)))))
    }

    mutating func start(_ now: Double, _ size: CGSize, _ random: inout VoiceBlobRandom) {
        guard !config.isCircle, config.isVisible, size != .zero else { return }
        running = true
        if cycle != nil {
            from = points(now)
            to = nil
        }
        next(now, size, &random)
    }

    mutating func stop(_ now: Double) {
        guard !config.isCircle else { return }
        running = false
        from = points(now)
        to = nil
        cycle = nil
    }

    mutating func advance(_ now: Double, _ size: CGSize, _ random: inout VoiceBlobRandom) {
        for _ in 0 ..< 8 {
            guard running, let c = cycle, now >= c.begin + c.duration else { return }
            from = to
            to = nil
            next(c.begin + c.duration, size, &random)
        }
        if let c = cycle, now >= c.begin + c.duration { cycle = (now, c.duration) }
    }

    private mutating func next(_ begin: Double, _ size: CGSize, _ random: inout VoiceBlobRandom) {
        let randomness = config.randomness(speedLevel)
        if from == nil { from = VoiceBlobGeometry.points(randomness: randomness, size: size, random: &random) }
        to = VoiceBlobGeometry.points(randomness: randomness, size: size, random: &random)
        cycle = (begin, config.duration(speedLevel))
        speedLevel = 0
    }
}

final class VoiceBlobState {
    private var key = Value.null
    private var blobs: [VoiceBlob] = []
    private var size = CGSize.zero
    private var random: VoiceBlobRandom
    private var active = false
    private var audioLevel: CGFloat = 0
    private var level: (value: CGFloat, target: CGFloat, at: Double) = (0, 0, 0)
    private var lastLevel = Double.nan
    private var spring: (curve: VoiceBlobSpring, from: Double, to: Double, begin: Double)?

    init(seed: UInt64 = .random(in: .min ... .max)) { random = VoiceBlobRandom(seed: seed) }

    static func of(_ e: Element) -> VoiceBlobState {
        let state = e.renderObject as? VoiceBlobState ?? VoiceBlobState()
        e.renderObject = state
        return state
    }

    func shown(_ now: Double) -> CGFloat {
        guard active else { return level.value }
        let current = VoiceBlobGeometry.smoothed(level.value, level.target, after: now - level.at)
        return abs(level.target - current) <= 0.001 ? level.target : current
    }

    private var hasWaves: Bool { blobs.prefix(2).contains { $0.config.isVisible } }

    func sync(_ input: VoiceBlobInput, now: Double) {
        if input.blobs != key || blobs.isEmpty { reset(input.blobs) }
        if input.size != size {
            size = input.size
            if active { for i in blobs.indices { blobs[i].start(now, size, &random) } }
        }
        if input.level != lastLevel {
            lastLevel = input.level
            let top = input.maxLevel > 0 ? CGFloat(input.maxLevel) : 1
            audioLevel = min(1, max(CGFloat(input.level) / top, 0))
            for i in blobs.indices { blobs[i].speedLevel = max(blobs[i].speedLevel, audioLevel) }
            if active { level = (shown(now), audioLevel, now) }
        }
        if input.animated != active { input.animated ? start(now) : stop(now) }
        for i in blobs.indices { blobs[i].advance(now, size, &random) }
    }

    private func reset(_ key: Value) {
        self.key = key
        let r = VoiceBlobConfig.ranges(key)
        blobs = [VoiceBlob(config: .wave(r[2])), VoiceBlob(config: .wave(r[1])), VoiceBlob(config: .small(r[0]))]
        size = .zero
        active = false
        audioLevel = 0
        level = (0, 0, 0)
        lastLevel = .nan
        spring = nil
    }

    private func start(_ now: Double) {
        active = true
        if hasWaves { spring = (.bounce, 0.1, 1, now) }
        for i in blobs.indices { blobs[i].start(now, size, &random) }
        level = (level.value, audioLevel, now)
    }

    private func stop(_ now: Double) {
        let current = shown(now)
        level = (current, current, now)
        active = false
        if hasWaves { spring = (.release, 1, 0.1, now) }
        for i in blobs.indices { blobs[i].stop(now) }
    }

    func moves(_ now: Double) -> Bool {
        guard blobs.contains(where: { $0.config.isVisible }) else { return false }
        if let spring, now - spring.begin < VoiceBlobSpring.playback { return true }
        return active && (blobs.contains { $0.running } || shown(now) != level.target)
    }

    func paint(_ c: Canvas, _ bounds: CGRect, _ ink: Ink, now: Double) {
        let wave = spring.map { $0.from + ($0.to - $0.from) * $0.curve.progress(now - $0.begin) } ?? 1
        let amount = shown(now), center = CGPoint(x: bounds.midX, y: bounds.midY)
        for (blob, fill) in zip(blobs, [ink.faded(0.15), ink.faded(0.3), ink]) where blob.config.isVisible {
            let scale = Double(blob.config.scale(amount)) * (blob.config.isCircle ? 1 : wave)
            guard scale > 0 else { continue }
            guard blob.config.isCircle else {
                guard let points = blob.points(now) else { continue }
                var inner = c
                inner.t = Affine.scale(scale, scale).then(.translation(Double(center.x), Double(center.y))).then(c.t)
                inner.fill(curve: VoiceBlobGeometry.bezier(points), fill)
                continue
            }
            let w = bounds.width * CGFloat(scale), h = bounds.height * CGFloat(scale)
            c.fill(CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h), Radii(Double(w) / 2).clamped(CGSize(width: w, height: h)), fill)
        }
    }
}

extension Canvas {
    func fill(curve: [CGPoint], _ ink: Ink) {
        guard let start = curve.first, alpha > 0 else { return }
        loom_path_begin()
        move(Double(start.x), Double(start.y))
        for i in stride(from: 1, to: curve.count - 2, by: 3) {
            cubic(Double(curve[i].x), Double(curve[i].y), Double(curve[i + 1].x), Double(curve[i + 1].y), Double(curve[i + 2].x), Double(curve[i + 2].y))
        }
        loom_path_close()
        loom_path_fill(ink.faded(alpha).packed, false)
    }
}
