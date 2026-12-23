import Foundation

public enum LoomSwipeTiming {
    public static let frameRate = 120.0
    public static let sampleWindow = 0.1
    public static let updateTimeout = 0.5
    public static let fillHold = 0.3
}

public enum LoomSwipeDelivery {
    case fill
    case awaitUpdate
    case close
}

public struct LoomSwipeChoice<Ink: Equatable>: Equatable {
    public let id: String
    public let title: String
    public let icon: String
    public let color: Ink
    public let iconColor: Ink
    public let textColor: Ink
    public let destructive: Bool
    public let fill: Bool
    public let closeOnUpdate: Bool
    public let group: String

    public init?(_ value: Value, ink: (ColorRef?, String) -> Ink) {
        guard case let .record(record) = value else { return nil }
        func color(_ key: String, _ fallback: String) -> Ink { ink(record[key].flatMap { ColorRef($0) }, fallback) }
        id = record["id"]?.text ?? ""
        title = record["title"]?.text ?? id
        icon = record["icon"]?.asString ?? ""
        self.color = color("color", "accent")
        iconColor = color("iconColor", "white")
        textColor = color("textColor", "secondary")
        destructive = record["destructive"]?.isTruthy ?? false
        fill = record["fill"]?.isTruthy ?? false
        closeOnUpdate = record["closeOnUpdate"]?.isTruthy ?? false
        group = record["animationGroup"]?.asString ?? id
    }

    public var delivery: LoomSwipeDelivery { fill ? .fill : closeOnUpdate ? .awaitUpdate : .close }

    public static func list(_ value: Value, ink: (ColorRef?, String) -> Ink) -> [Self] {
        (value.asList ?? []).compactMap { Self($0, ink: ink) }
    }

    public static func primary(_ options: [Self], direction: CGFloat) -> Self? { direction > 0 ? options.first : options.last }

    public static func haveSameStructure(_ a: [Self], _ b: [Self]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { $0.group == $1.group && $0.destructive == $1.destructive }
    }
}

public struct LoomSwipeOptionLists: Equatable {
    public let leading: Value
    public let trailing: Value

    public init(_ record: LoomRecord) {
        leading = record["leading"] ?? .null
        trailing = record["trailing"] ?? .null
    }

    public func side(direction: CGFloat, rightToLeft: Bool) -> Value { (direction > 0) != rightToLeft ? leading : trailing }

    public func options<Ink>(direction: CGFloat, rightToLeft: Bool, ink: (ColorRef?, String) -> Ink) -> [LoomSwipeChoice<Ink>] {
        let list = LoomSwipeChoice.list(side(direction: direction, rightToLeft: rightToLeft), ink: ink)
        return rightToLeft ? list.reversed() : list
    }
}

public struct LoomSwipeSpec {
    public let record: LoomRecord

    public init(_ record: LoomRecord) { self.record = record }

    public init?(_ value: Value) {
        guard case let .record(record) = value else { return nil }
        self.record = record
    }

    public static func active(_ element: Element) -> LoomSwipeSpec? {
        guard !element.style.disabled, element.style.onReveal != nil else { return nil }
        return LoomSwipeSpec(element.style.reveal)
    }

    public var lists: LoomSwipeOptionLists { LoomSwipeOptionLists(record) }
    public var isDrag: Bool { record["drag"]?.isTruthy == true }
    public var hasEdge: Bool { record["edge"] != nil }
    public var usesPills: Bool { record["style"]?.asString == "pills" }
    public var trailingInset: CGFloat { CGFloat(record["trailingInset"]?.asDouble ?? 0) }
    public var surface: ColorRef? { record["surface"].flatMap { ColorRef($0) } }
    public var surfaceRadius: CGFloat { CGFloat(record["surfaceRadius"]?.asDouble ?? 14) }
    public var surfaceInset: CGFloat { CGFloat(record["surfaceInset"]?.asDouble ?? 3) }

    public var offersSwipe: Bool {
        let lists = self.lists
        return isDrag
            ? lists.leading.isTruthy || lists.trailing.isTruthy
            : lists.leading.asList?.isEmpty == false || lists.trailing.asList?.isEmpty == false
    }

    public func allowsDrag(direction: CGFloat, rightToLeft: Bool) -> Bool {
        lists.side(direction: direction, rightToLeft: rightToLeft).isTruthy
    }

    public func edgeClaims(x: CGFloat, width: CGFloat) -> Bool {
        guard let zone = record["edge"]?.asDouble, zone > 0 else { return true }
        return x <= CGFloat(zone) || x >= width - CGFloat(zone)
    }

    public static func rowSize(_ size: CGSize, trailingInset: CGFloat) -> CGSize {
        CGSize(width: max(0, size.width - max(0, trailingInset)), height: size.height)
    }

    public static func dragReport(phase: String, translation: CGFloat, velocity: CGFloat, width: CGFloat, rightToLeft: Bool) -> Value {
        let sign: CGFloat = rightToLeft ? -1 : 1
        let progress = width > 0 ? min(1, max(-1, translation * sign / width)) : 0
        return .record(LoomRecord([
            "phase": .string(phase),
            "progress": .double(Double(progress)),
            "translation": .double(Double(translation * sign)),
            "velocity": .double(Double(velocity * sign)),
        ]))
    }
}

public struct LoomSwipeSamples {
    private var samples: [(time: Double, translation: CGFloat)] = []

    public init() {}

    public var translation: CGFloat { samples.last?.translation ?? 0 }

    public var lastInterval: Double? {
        samples.count < 2 ? nil : samples[samples.count - 1].time - samples[samples.count - 2].time
    }

    public mutating func add(_ translation: CGFloat, at time: Double) {
        samples.append((time, translation))
        samples.removeAll { time - $0.time > LoomSwipeTiming.sampleWindow }
    }

    public mutating func removeAll() { samples = [] }

    public func velocity(at time: Double) -> CGFloat {
        guard let first = samples.first, let last = samples.last, time - last.time <= LoomSwipeTiming.sampleWindow else { return 0 }
        let elapsed = last.time - first.time
        guard elapsed > 0.008 else { return 0 }
        return (last.translation - first.translation) / CGFloat(elapsed)
    }
}

public extension LoomSwipeMotion {
    var isMoving: Bool { abs(body.value) >= 0.1 || abs(body.velocity) >= 5 }

    mutating func advance(from start: Double, to end: Double) {
        var time = start
        while end - time > 0.000001, !isAtRest {
            let step = min(1 / LoomSwipeTiming.frameRate, end - time)
            advance(by: step)
            time += step
        }
    }

    mutating func fill(width: CGFloat, animated: Bool) {
        settle(to: Double(width + 74), velocity: body.velocity, animated: animated, filling: true)
    }

    mutating func reconfigure(_ parameters: LoomSwipeParameters, animated: Bool) {
        configure(parameters)
        guard state == .open || state == .settling(open: true) else { return }
        settle(to: parameters.openDistance, velocity: body.velocity, animated: animated)
    }
}
