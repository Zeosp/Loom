import Foundation
import LoomCore

final class ColorPickerState {
    private(set) weak var element: Element?
    private(set) var hsv = LoomHSV(hue: 0, saturation: 1, brightness: 1)
    private var configured = false
    private var applied: UInt32?
    private var part: ColorPickerPart?
    private var lastEmitted = ""

    init(_ e: Element) { element = e }

    func sync(_ e: Element) {
        guard let hex = e.style.markers.asString, let rgb = LoomHSV.rgb(hex), rgb != applied, let next = LoomHSV(hex: hex) else { return }
        applied = rgb
        if rgb != LoomHSV.rgb(hsv.hex) || !configured { hsv = next }
        configured = true
    }

    func press(at p: CGPoint, in size: CGSize) -> String? {
        let geometry = ColorPickerGeometry(size), part = geometry.part(at: p, hsv)
        self.part = part
        hsv = geometry.pick(hsv, part, at: p, clampX: false)
        return emit(force: true)
    }

    func drag(to p: CGPoint, in size: CGSize) -> String? {
        guard let part else { return nil }
        hsv = ColorPickerGeometry(size).pick(hsv, part, at: p, clampX: true)
        return emit(force: false)
    }

    func release() -> String? {
        guard part != nil else { return nil }
        defer { part = nil }
        return emit(force: true)
    }

    func cancel() { part = nil }

    private func emit(force: Bool) -> String? {
        let hex = hsv.hex
        guard force || hex != lastEmitted else { return nil }
        lastEmitted = hex
        return hex
    }
}

final class ColorPickers {
    private var states: [ObjectIdentifier: ColorPickerState] = [:]

    func state(_ e: Element) -> ColorPickerState {
        let state: ColorPickerState
        if let known = states[ObjectIdentifier(e)], known.element === e {
            state = known
        } else {
            states = states.filter { $0.value.element != nil }
            state = ColorPickerState(e)
            states[ObjectIdentifier(e)] = state
        }
        state.sync(e)
        return state
    }
}
