import Foundation
import LoomCore

final class KeyEntry {
    var clicks = 1
    private(set) var value = LoomKeyEntryValue(text: "", selection: 0..<0)

    static func of(_ e: Element) -> KeyEntry {
        let entry = e.renderObject as? KeyEntry ?? KeyEntry()
        e.renderObject = entry
        entry.value = LoomKeyEntryValue(text: e.style.text, markers: e.style.markers)
        return entry
    }

    static func command(_ key: String, modifiers: UInt32) -> (name: String, shift: Bool)? {
        let shift = modifiers & 1 != 0, far = modifiers & 20 != 0
        switch key {
        case "backspace": return (far ? "deleteToStart" : "deleteBackward", false)
        case "delete": return (far ? "deleteToEnd" : "deleteForward", false)
        case "left": return (far ? "home" : "left", shift)
        case "right": return (far ? "end" : "right", shift)
        case "up", "home": return ("home", shift)
        case "down", "end": return ("end", shift)
        default: return nil
        }
    }
}
