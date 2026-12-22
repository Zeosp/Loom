import Foundation
import LoomCore

extension Painter {
    func timePicker(_ e: Element, _ c: Canvas, _ bounds: CGRect) {
        let picker = TimePicker.of(e)
        picker.sync(e)
        let frames = picker.frames(in: bounds.size, type)
        let text = palette.ink(.token("text"), "text"), separator = palette.ink(.token("secondary"), "secondary")
        let accent = palette.ink(.token("accent"), "accent"), selected = palette.ink(.token("accentText"), "accentText")
        for frame in frames.separators.prefix(frames.fields.count - 1) {
            c.text(frames.colon, x: Double(frame.minX), y: Double(frame.minY), width: Double(frame.width), align: .start, tint: separator)
        }
        for (i, frame) in frames.fields.enumerated() {
            let on = picker.focused == i, block = frames.texts[i]
            if on { c.fill(frame, Radii(Double(LoomTimeGeometry.fieldRadius)), accent) }
            let x = frame.minX + ((frame.width - block.size.width) / 2).rounded() + (block.size.width - CGFloat(block.widths[0])) / 2
            c.text(block, x: Double(x), y: Double(frame.minY + ((frame.height - block.size.height) / 2).rounded()), width: Double(block.size.width), align: .start, tint: on ? selected : text)
        }
    }
}
