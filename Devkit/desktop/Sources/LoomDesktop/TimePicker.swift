import Foundation
import LoomCore

final class TimePicker {
    struct Frames {
        let texts: [TextBlock]
        let colon: TextBlock
        let fields: [CGRect]
        let separators: [CGRect]
    }

    static let face = Face(family: Palette.system, size: 13, weight: Palette.weight("regular"))
    private static let black = Ink(0, 0, 0)

    private(set) var time = LoomTimeValue(hours: 0, minutes: 0)
    private(set) var focused: Int?
    private var first = false

    static func of(_ e: Element) -> TimePicker {
        if let known = e.renderObject as? TimePicker { return known }
        let picker = TimePicker()
        picker.sync(e)
        e.renderObject = picker
        return picker
    }

    func sync(_ e: Element) {
        let next = LoomTimeValue(e.style.markers)
        guard next != time else { return }
        if let f = focused, next.field(at: f) != time.field(at: f) { first = true }
        time = next
        if let f = focused, f >= next.fields.count { focused = next.fields.count - 1 }
    }

    func frames(in size: CGSize, _ type: Typesetter) -> Frames {
        let inset = LoomTimeGeometry.fieldInset
        let texts = time.fields.map { type.line(LoomTimeValue.digits($0), Self.face, Self.black) }, colon = type.line(":", Self.face, Self.black)
        let laid = LoomTimeGeometry(size).frames(fields: texts.map { CGSize(width: $0.size.width + inset.width, height: $0.size.height + inset.height) }, separator: colon.size)
        return Frames(texts: texts, colon: colon, fields: laid.fields, separators: laid.separators)
    }

    func field(at p: CGPoint, in size: CGSize, _ type: Typesetter) -> Int? {
        frames(in: size, type).fields.firstIndex { $0.contains(p) }
    }

    func focus(_ index: Int) {
        guard time.fields.indices.contains(index), focused != index else { return }
        focused = index
        first = true
    }

    func blur() {
        focused = nil
        first = false
    }

    func move(right: Bool) { focus(time.neighbor(of: focused, right: right)) }

    func type(_ digit: Int) -> LoomTimeValue? {
        guard let f = focused, let typed = time.typing(digit, into: f, restarting: first) else { return nil }
        if typed.joined { move(right: true) } else { first = false }
        time = typed.time
        return typed.time
    }
}
