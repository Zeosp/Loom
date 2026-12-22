import Foundation

public struct LoomTimeValue: Equatable {
    public var hours: Int
    public var minutes: Int
    public var seconds: Int?

    public init(hours: Int, minutes: Int, seconds: Int? = nil) {
        self.hours = hours
        self.minutes = minutes
        self.seconds = seconds
    }

    public init(_ value: Value) {
        guard case let .record(r) = value else {
            self.init(hours: 0, minutes: 0)
            return
        }
        let seconds = r["seconds"] ?? .null
        self.init(hours: r["hours"]?.asInt ?? 0, minutes: r["minutes"]?.asInt ?? 0, seconds: seconds == .null ? nil : seconds.asInt)
    }

    public var value: Value {
        .record(["hours": .int(hours), "minutes": .int(minutes), "seconds": seconds.map { .int($0) } ?? .null])
    }

    public var fields: [Int] { [hours, minutes] + (seconds.map { [$0] } ?? []) }

    public var text: String { fields.map(Self.digits).joined(separator: ":") }

    public func field(at index: Int) -> Int? {
        switch index {
        case 0: return hours
        case 1: return minutes
        case 2: return seconds
        default: return nil
        }
    }

    public func setting(_ field: Int, _ v: Int) -> LoomTimeValue {
        var t = self
        switch field {
        case 0: t.hours = v
        case 1: t.minutes = v
        default: t.seconds = v
        }
        return t
    }

    public static func digits(_ v: Int) -> String { v < 10 ? "0\(v)" : "\(v)" }

    public static func maximum(_ field: Int) -> Int { field == 0 ? 23 : 59 }

    public func neighbor(of field: Int?, right: Bool) -> Int {
        let count = fields.count, current = field ?? 0
        if right { return current + 1 < count ? current + 1 : 0 }
        return current > 0 ? current - 1 : count - 1
    }

    public func typing(_ digit: Int, into field: Int, restarting: Bool) -> (time: LoomTimeValue, joined: Bool)? {
        guard let current = self.field(at: field) else { return nil }
        guard !restarting, current > 0, current < 10 else { return (setting(field, digit), false) }
        return (setting(field, min(current * 10 + digit, Self.maximum(field))), true)
    }
}

public struct LoomTimeGeometry: Equatable {
    public static let fieldInset = CGSize(width: 6, height: 4)
    public static let fieldRadius: CGFloat = 4

    public var size: CGSize

    public init(_ size: CGSize) { self.size = size }

    public func frames(fields: [CGSize], separator: CGSize) -> (fields: [CGRect], separators: [CGRect]) {
        guard fields.count >= 2 else { return ([], []) }
        let hours = fields[0], minutes = fields[1]
        let minutesX = fields.count < 3 ? size.width - minutes.width - 30 : ((size.width - minutes.width) / 2).rounded()
        func place(_ x: CGFloat, _ item: CGSize) -> CGRect { CGRect(x: x, y: ((size.height - item.height) / 2).rounded(), width: item.width, height: item.height) }
        var frames = [place(minutesX - hours.width - separator.width - 5, hours), place(minutesX, minutes)]
        if fields.count > 2 { frames.append(place(minutesX + minutes.width + separator.width + 5, fields[2])) }
        return (frames, [place(minutesX - separator.width - 2, separator), place(minutesX + minutes.width + 3, separator)])
    }
}
