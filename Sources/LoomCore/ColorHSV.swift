import Foundation

public let loomHexUpperDigits: [UInt8] = Array("0123456789ABCDEF".utf8)
public let loomHexLowerDigits: [UInt8] = Array("0123456789abcdef".utf8)

@inlinable
public func loomColorByte(_ component: CGFloat) -> Int {
    Int((min(1, max(0, component)) * 255).rounded())
}

public func loomFormatRGBHex(red: CGFloat, green: CGFloat, blue: CGFloat, uppercase: Bool = false) -> String {
    let r = loomColorByte(red)
    let g = loomColorByte(green)
    let b = loomColorByte(blue)
    let digits = uppercase ? loomHexUpperDigits : loomHexLowerDigits
    let bytes: [UInt8] = [
        0x23,
        digits[r >> 4], digits[r & 15],
        digits[g >> 4], digits[g & 15],
        digits[b >> 4], digits[b & 15]
    ]
    return String(decoding: bytes, as: UTF8.self)
}

public struct LoomHSV: Equatable {
    public var hue: CGFloat
    public var saturation: CGFloat
    public var brightness: CGFloat

    public init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }

    public init?(hex: String) {
        guard let rgb = LoomHSV.rgb(hex) else { return nil }
        let r = CGFloat((rgb >> 16) & 0xff) / 255, g = CGFloat((rgb >> 8) & 0xff) / 255, b = CGFloat(rgb & 0xff) / 255
        let high = max(r, g, b), delta = high - min(r, g, b)
        guard delta > 0 else {
            self.init(hue: 0, saturation: 0, brightness: high)
            return
        }
        let sector = high == r ? (g - b) / delta : high == g ? (b - r) / delta + 2 : (r - g) / delta + 4
        self.init(hue: (sector / 6 + 1).truncatingRemainder(dividingBy: 1), saturation: delta / high, brightness: high)
    }

    public var rgb: (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let v = brightness, s = saturation
        guard s > 0 else { return (v, v, v) }
        var h = hue * 6
        if h >= 6 { h = 0 }
        let i = Int(h), f = h - CGFloat(i)
        let p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        switch i {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }

    public var hex: String {
        let c = rgb
        return loomFormatRGBHex(red: c.red, green: c.green, blue: c.blue)
    }

    public static func rgb(_ s: String) -> UInt32? {
        var body = Substring(s)
        if body.hasPrefix("#") { body = body.dropFirst() }
        guard body.count >= 6 else { return nil }
        return UInt32(body.prefix(6), radix: 16)
    }
}

public enum ColorPickerPart { case color, brightness }

public struct ColorPickerGeometry: Equatable {
    public static let inset: CGFloat = 42
    public static let knobSide: CGFloat = 45
    public static let pointerSize = CGSize(width: 12, height: 42)

    public var size: CGSize

    public init(_ size: CGSize) { self.size = size }

    public var colorHeight: CGFloat { size.height - 40 }

    public var barFrame: CGRect { CGRect(x: Self.inset, y: size.height - 40, width: size.width - Self.inset * 2, height: 29) }

    public func knobOrigin(_ hsv: LoomHSV) -> CGPoint {
        let side = Self.knobSide, height = colorHeight
        let x = -side / 2 + size.width * hsv.hue
        let y = -side / 2 + height * (1 - hsv.saturation)
        return CGPoint(x: max(0, min(x, size.width - side)), y: max(0, min(y, height - side)))
    }

    public func pointerFrame(_ hsv: LoomHSV) -> CGRect {
        let p = Self.pointerSize, inset = Self.inset
        return CGRect(origin: CGPoint(x: inset - p.width / 2 + (size.width - inset * 2) * (1 - hsv.brightness), y: size.height - 46), size: p)
    }

    public func part(at location: CGPoint, _ hsv: LoomHSV) -> ColorPickerPart {
        barFrame.contains(location) || pointerFrame(hsv).contains(location) ? .brightness : .color
    }

    public func pick(_ hsv: LoomHSV, _ part: ColorPickerPart, at location: CGPoint, clampX: Bool) -> LoomHSV {
        var next = hsv
        switch part {
        case .color:
            let x = clampX ? min(max(location.x, 1), size.width) : location.x
            next.hue = max(0, min(1, x / size.width))
            next.saturation = max(0, min(1, 1 - location.y / colorHeight))
        case .brightness:
            let bar = barFrame
            next.brightness = max(0, min(1, 1 - (location.x - bar.minX) / bar.width))
        }
        return next
    }
}
