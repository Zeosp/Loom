import AppKit
import LoomCore

@_spi(LoomBench) public enum SnapshotReplay {
    static var time: Double?
    static var pending: [(Double, () -> Void)] = []

    private static var savedRandom = VoiceBlobShape.random
    private static var savedClock = ScrollLayer.indicatorClock
    private static var savedSchedule = ScrollLayer.scheduleIndicatorWork

    public static func begin(_ seed: UInt64) {
        savedRandom = VoiceBlobShape.random
        savedClock = ScrollLayer.indicatorClock
        savedSchedule = ScrollLayer.scheduleIndicatorWork
        ScrollLayer.indicatorClock = { time ?? CACurrentMediaTime() }
        ScrollLayer.scheduleIndicatorWork = { delay, work in
            pending.append(((time ?? 0) + delay, work))
        }
        pending.removeAll()
        time = 0
        VoiceBlobShape.random = VoiceBlobRandom(seed: seed)
    }

    public static func advance(_ now: Double) {
        time = now
        while let i = pending.indices.min(by: { pending[$0].0 < pending[$1].0 }), pending[i].0 <= now {
            pending.remove(at: i).1()
        }
    }

    public static func end() {
        ScrollLayer.indicatorClock = savedClock
        ScrollLayer.scheduleIndicatorWork = savedSchedule
        VoiceBlobShape.random = savedRandom
        time = nil
        pending.removeAll()
    }
}

final class VoiceBlobShape {
    static let noActions: [String: CAAction] = ["position": NSNull(), "bounds": NSNull(), "path": NSNull(), "transform": NSNull(), "fillColor": NSNull(), "hidden": NSNull(), "onOrderIn": NSNull(), "onOrderOut": NSNull(), "sublayers": NSNull()]
    static let morphKey = "blobMorph"
    static let levelKey = "blobLevel"
    static let morphSegments = 4
    static var random = VoiceBlobRandom(seed: UInt64(arc4random()) << 32 | UInt64(arc4random()))
    static let easeOut = CAMediaTimingFunction(name: .easeOut)
    static let linear = CAMediaTimingFunction(name: .linear)

    let container = CALayer()
    let shape = CAShapeLayer()
    var config: VoiceBlobConfig
    var size: CGSize = .zero
    var speedLevel: CGFloat = 0
    var fromPoints: [CGPoint]?
    var toPoints: [CGPoint]?
    var cycle: (begin: CFTimeInterval, duration: Double)?
    var generation = 0
    var running = false

    init(_ config: VoiceBlobConfig) {
        self.config = config
        container.anchorPoint = .zero
        container.actions = VoiceBlobShape.noActions
        shape.actions = VoiceBlobShape.noActions
        shape.strokeColor = nil
        shape.transform = CATransform3DMakeScale(config.minScale, config.minScale, 1)
        container.addSublayer(shape)
    }

    var isVisible: Bool { config.isVisible }

    func scale(_ level: CGFloat) -> CGFloat { config.scale(level) }

    func layout(_ bounds: CGRect) {
        container.frame = bounds
        shape.position = CGPoint(x: bounds.midX, y: bounds.midY)
        if config.isCircle {
            let half = bounds.width * 0.5
            shape.path = CGPath(roundedRect: bounds.offsetBy(dx: -half, dy: -half), cornerWidth: half, cornerHeight: half, transform: nil)
        }
        size = bounds.size
    }

    static func path(_ points: [CGPoint]) -> CGPath {
        let curve = VoiceBlobGeometry.bezier(points)
        let path = CGMutablePath()
        path.move(to: curve[0])
        for i in stride(from: 1, to: curve.count, by: 3) { path.addCurve(to: curve[i + 2], control1: curve[i], control2: curve[i + 1]) }
        path.closeSubpath()
        return path
    }

    func currentProgress(_ now: CFTimeInterval) -> CGFloat {
        guard let c = cycle else { return 0 }
        let t = max(0, min(1, (now - c.begin) / c.duration))
        return CGFloat(VoiceBlobGeometry.easeOut(t))
    }

    func currentPoints(_ now: CFTimeInterval) -> [CGPoint]? {
        guard let from = fromPoints else { return nil }
        guard let to = toPoints else { return from }
        return VoiceBlobGeometry.lerp(from, to, currentProgress(now))
    }

    func start(_ now: CFTimeInterval) {
        guard !config.isCircle, isVisible, size != .zero else { return }
        running = true
        if cycle != nil {
            fromPoints = currentPoints(now)
            toPoints = nil
        }
        nextCycle(begin: now, immediate: true)
    }

    func stop(_ now: CFTimeInterval) {
        guard !config.isCircle else { return }
        running = false
        generation += 1
        if let current = currentPoints(now) {
            fromPoints = current
            shape.path = VoiceBlobShape.path(current)
        }
        toPoints = nil
        cycle = nil
        shape.removeAnimation(forKey: VoiceBlobShape.morphKey)
    }

    func cycleEnded(_ gen: Int) {
        guard running, gen == generation, let c = cycle else { return }
        fromPoints = toPoints
        toPoints = nil
        nextCycle(begin: c.begin + c.duration, immediate: false)
    }

    private func nextCycle(begin: CFTimeInterval, immediate: Bool) {
        generation += 1
        let randomness = config.randomness(speedLevel)
        if fromPoints == nil { fromPoints = VoiceBlobGeometry.points(randomness: randomness, size: size, random: &VoiceBlobShape.random) }
        let to = VoiceBlobGeometry.points(randomness: randomness, size: size, random: &VoiceBlobShape.random)
        toPoints = to
        let duration = config.duration(speedLevel)
        speedLevel = 0
        cycle = (begin, duration)
        guard let from = fromPoints else { return }
        let steps = VoiceBlobShape.morphSegments
        var values: [CGPath] = []
        values.reserveCapacity(steps + 1)
        for i in 0 ... steps {
            values.append(VoiceBlobShape.path(VoiceBlobGeometry.lerp(from, to, CGFloat(i) / CGFloat(steps))))
        }
        let a = CAKeyframeAnimation(keyPath: "path")
        a.values = values
        a.calculationMode = .linear
        a.timingFunction = VoiceBlobShape.easeOut
        a.duration = duration
        if !immediate { a.beginTime = shape.convertTime(begin, from: nil) }
        a.fillMode = .both
        a.isRemovedOnCompletion = true
        if SnapshotReplay.time != nil {
            SnapshotReplay.pending.append((begin + duration, { [weak self, generation] in
                self?.cycleEnded(generation)
            }))
        } else {
            a.delegate = LoomAnimationCompletion { [weak self, generation] finished in
                if finished { self?.cycleEnded(generation) }
            }
        }
        shape.path = values[steps]
        shape.add(a, forKey: VoiceBlobShape.morphKey)
    }
}

final class VoiceBlobLayer: LoomLayer {
    static let segmentError: [(Int, CGFloat)] = [(2, 0.082), (3, 0.026), (4, 0.0104), (6, 0.0027), (8, 0.001)]
    static let bounceSettling: CFTimeInterval = {
        let a = CASpringAnimation()
        a.mass = 5
        a.stiffness = 900
        a.damping = 88
        return a.settlingDuration
    }()

    var blobs: [VoiceBlobShape] = []
    var configKey: Value = .null
    var active = false
    var audioLevel: CGFloat = 0
    var level: (value: CGFloat, target: CGFloat, at: CFTimeInterval) = (0, 0, 0)
    var lastLevel: Double = .nan
    var springCenter: CGPoint = .zero
    let waves = CALayer()
    var pending = false

    override func commonInit() {
        super.commonInit()
        masksToBounds = false
        waves.anchorPoint = .zero
        waves.actions = VoiceBlobShape.noActions
        addSublayer(waves)
    }

    func reset() {
        for b in blobs {
            b.stop(SnapshotReplay.time ?? CACurrentMediaTime())
            b.container.removeFromSuperlayer()
        }
        waves.removeAllAnimations()
        blobs = []
        configKey = .null
        active = false
        pending = false
        audioLevel = 0
        level = (0, 0, 0)
        lastLevel = .nan
    }

    func presentationLevel(_ now: CFTimeInterval) -> CGFloat {
        guard active else { return level.value }
        return VoiceBlobGeometry.smoothed(level.value, level.target, after: now - level.at)
    }

    override func configure(_ e: Element, theme: LoomTheme) {
        let s = e.style
        if s.blobs != configKey || blobs.isEmpty {
            reset()
            configKey = s.blobs
            let r = VoiceBlobConfig.ranges(s.blobs)
            blobs = [VoiceBlobShape(.wave(r[2])), VoiceBlobShape(.wave(r[1])), VoiceBlobShape(.small(r[0]))]
            waves.addSublayer(blobs[0].container)
            waves.addSublayer(blobs[1].container)
            addSublayer(blobs[2].container)
            layoutContent()
        }
        let color = theme.color(s.foreground ?? s.tint, default: "accent")
        let fills = [color.copy(alpha: color.alpha * 0.15), color.copy(alpha: color.alpha * 0.3), color]
        for (b, f) in zip(blobs, fills) where b.shape.fillColor != f { b.shape.fillColor = f }
        let now = SnapshotReplay.time ?? CACurrentMediaTime()
        let raw = s.value
        if raw != lastLevel {
            lastLevel = raw
            let maxLevel = s.maxValue > 0 ? CGFloat(s.maxValue) : 1
            let normalized = min(1, max(CGFloat(raw) / maxLevel, 0))
            for b in blobs { b.speedLevel = max(b.speedLevel, normalized) }
            audioLevel = normalized
            if active && !pending { retarget(now) }
        }
        if s.animated != active {
            if s.animated { start(now) } else { stop(now) }
        }
    }

    private func retarget(_ now: CFTimeInterval) {
        let current = presentationLevel(now)
        level = (current, audioLevel, now)
        applyLevel(now)
    }

    private func applyLevel(_ now: CFTimeInterval) {
        let delta = level.target - level.value
        let visible = blobs.filter(\.isVisible)
        guard abs(delta) > 0.0005 else {
            for b in visible {
                b.shape.removeAnimation(forKey: VoiceBlobShape.levelKey)
                let sc = b.scale(level.target)
                b.shape.transform = CATransform3DMakeScale(sc, sc, 1)
            }
            return
        }
        let settle = Double(log(0.001 / abs(delta)) / (60 * log(VoiceBlobGeometry.decay)))
        let amplitude = visible.map { ($0.config.maxScale - $0.config.minScale) * max(bounds.width, bounds.height) }.max() ?? 0
        let reach = abs(delta) * amplitude
        let segments = VoiceBlobLayer.segmentError.first { $0.1 * reach < 0.05 }?.0 ?? 8
        let lambda = 60 * log(1 / Double(VoiceBlobGeometry.decay))
        let a = lambda * settle / Double(segments)
        let e = exp(-a)
        let timing = CAMediaTimingFunction(controlPoints: 1.0 / 3, Float(a / (1 - e) / 3), 2.0 / 3, Float(1 - a * e / (1 - e) / 3))
        let timings = [CAMediaTimingFunction](repeating: timing, count: segments)
        var levels: [CGFloat] = []
        levels.reserveCapacity(segments + 1)
        var k: CGFloat = 1
        for _ in 0 ... segments {
            levels.append(level.value * k + level.target * (1 - k))
            k *= CGFloat(e)
        }
        for b in visible {
            let anim = CAKeyframeAnimation(keyPath: "transform.scale")
            anim.values = levels.map { NSNumber(value: Double(b.scale($0))) }
            anim.timingFunctions = timings
            anim.calculationMode = .linear
            anim.duration = settle
            anim.fillMode = .both
            anim.isRemovedOnCompletion = true
            let sc = b.scale(level.target)
            b.shape.transform = CATransform3DMakeScale(sc, sc, 1)
            b.shape.add(anim, forKey: VoiceBlobShape.levelKey)
        }
    }

    private func freezeLevel(_ now: CFTimeInterval) {
        let current = presentationLevel(now)
        level = (current, current, now)
        for b in blobs where b.isVisible {
            b.shape.removeAnimation(forKey: VoiceBlobShape.levelKey)
            let sc = b.scale(current)
            b.shape.transform = CATransform3DMakeScale(sc, sc, 1)
        }
    }

    private func start(_ now: CFTimeInterval) {
        active = true
        if blobs.prefix(2).contains(where: \.isVisible) { spring(waves, from: 0.1, to: 1, bounce: true) }
        pending = true
        if let time = SnapshotReplay.time {
            SnapshotReplay.pending.append((time, { [weak self] in self?.flushStart() }))
        } else {
            DispatchQueue.main.async { [weak self] in self?.flushStart() }
        }
    }

    private func flushStart() {
        guard pending, active else { return }
        pending = false
        let now = SnapshotReplay.time ?? CACurrentMediaTime()
        for b in blobs { b.start(now) }
        level = (level.value, audioLevel, now)
        applyLevel(now)
    }

    private func stop(_ now: CFTimeInterval) {
        if pending {
            pending = false
            level = (level.value, level.value, now)
        } else {
            freezeLevel(now)
        }
        active = false
        if blobs.prefix(2).contains(where: \.isVisible) { spring(waves, from: 1, to: 0.1, bounce: false) }
        for b in blobs { b.stop(now) }
    }

    private func centered(_ s: CGFloat) -> CATransform3D {
        var t = CATransform3DMakeTranslation(springCenter.x, springCenter.y, 0)
        t = CATransform3DScale(t, s, s, 1)
        return CATransform3DTranslate(t, -springCenter.x, -springCenter.y, 0)
    }

    private func spring(_ layer: CALayer, from: CGFloat, to: CGFloat, bounce: Bool) {
        let a = CASpringAnimation(keyPath: "transform")
        if bounce {
            a.mass = 5
            a.stiffness = 900
            a.damping = 88
            a.duration = VoiceBlobLayer.bounceSettling
        } else {
            a.mass = 3
            a.stiffness = 1000
            a.damping = 500
            a.duration = 0.5
        }
        a.initialVelocity = 0
        a.timingFunction = VoiceBlobShape.linear
        a.fromValue = NSValue(caTransform3D: centered(from))
        a.toValue = NSValue(caTransform3D: centered(to))
        a.isRemovedOnCompletion = bounce
        a.fillMode = .forwards
        a.speed = Float(a.duration / 0.6)
        layer.add(a, forKey: "transform")
    }

    override func layoutContent() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let scale = max(1, contentsScale)
        springCenter = CGPoint(x: floor(bounds.width / 2 * scale) / scale, y: floor(bounds.height / 2 * scale) / scale)
        let now = SnapshotReplay.time ?? CACurrentMediaTime()
        waves.frame = bounds
        for b in blobs {
            b.container.contentsScale = scale
            b.shape.contentsScale = scale
            let changed = b.size != bounds.size
            b.layout(bounds)
            if changed && active && !pending { b.start(now) }
        }
        CATransaction.commit()
    }
}
