import CLoomHost
import Foundation
import LoomCore

extension Painter {
    private static let spectrum: [(at: Double, ink: Ink)] = ([(0, 0xff0000), (0.16667, 0xffff00), (0.33333, 0x00ff00), (0.5, 0x00ffff), (0.66667, 0x0000ff), (0.83334, 0xff00ff), (1, 0xff0000)] as [(Double, UInt32)]).map { (at: $0.0, ink: Ink(rgb: $0.1)) }

    private func plane(_ c: Canvas, _ rect: CGRect, brightness: Double) {
        let runs = c.t.isStraight ? [Self.spectrum[...]] : (1..<Self.spectrum.count).map { Self.spectrum[($0 - 1)...$0] }
        for run in runs {
            guard let first = run.first, let last = run.last else { continue }
            let span = last.at - first.at
            let part = CGRect(x: rect.minX + rect.width * first.at, y: rect.minY, width: rect.width * span, height: rect.height)
            c.fill(part, Radii(), nil, gradient: Gradient(stops: run.map { (at: ($0.at - first.at) / span, ink: $0.ink) }, angle: 90))
        }
        c.fill(rect, Radii(), nil, gradient: Gradient(stops: [(0, Ink(1, 1, 1, 0)), (1, Ink(1, 1, 1))], angle: 180))
        c.fill(rect, Ink(0, 0, 0, 1 - brightness))
    }

    private func pointer(_ c: Canvas, _ frame: CGRect) {
        let x = Double(frame.minX), y = Double(frame.minY)
        for points in [[(0.5, 0.5), (11.5, 0.5), (6.0, 6.5)], [(0.5, 41.5), (6.0, 35.5), (11.5, 41.5)]] {
            loom_path_begin()
            for (i, p) in points.enumerated() { if i == 0 { c.move(x + p.0, y + p.1) } else { c.line(x + p.0, y + p.1) } }
            loom_path_close()
            loom_path_fill(Ink(0, 0, 0).faded(c.alpha).packed, false)
            loom_path_stroke(Ink(1, 1, 1).faded(c.alpha).packed, Float(c.t.magnitude), 1, 0)
        }
    }

    func colorPicker(_ e: Element, _ c: Canvas, _ bounds: CGRect, _ radii: Radii) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let hsv = pickers.state(e).hsv, rgb = hsv.rgb, geometry = ColorPickerGeometry(bounds.size), brightness = Double(hsv.brightness)
        c.clipping(bounds, radii) { c in
            c.fill(bounds, Ink(brightness, brightness, brightness))
            plane(c, CGRect(x: 0, y: 0, width: bounds.width, height: max(0, geometry.colorHeight)), brightness: brightness)
            let bar = geometry.barFrame, inner = bar.insetBy(dx: 1, dy: 1), top = LoomHSV(hue: hsv.hue, saturation: hsv.saturation, brightness: 1).rgb
            c.fill(bar, Radii(Double(bar.height) / 2), Ink(1, 1, 1))
            c.fill(inner, Radii(Double(inner.height) / 2), nil, gradient: Gradient(stops: [(0, Ink(Double(top.red), Double(top.green), Double(top.blue))), (1, Ink(0, 0, 0))], angle: 90))
            let side = ColorPickerGeometry.knobSide, origin = geometry.knobOrigin(hsv), knob = CGRect(x: origin.x, y: origin.y, width: side, height: side)
            let disc = knob.insetBy(dx: 4, dy: 4)
            c.shadow(disc, radius: Double(disc.width) / 2, dx: 0, dy: 1.5, blur: 4.5, Ink(0, 0, 0, 0.25))
            c.fill(knob.insetBy(dx: 3, dy: 3), Radii(Double(side) / 2 - 3), Ink(1, 1, 1))
            c.fill(disc, Radii(Double(disc.width) / 2), Ink(Double(rgb.red), Double(rgb.green), Double(rgb.blue)))
            pointer(c, geometry.pointerFrame(hsv))
        }
    }
}
