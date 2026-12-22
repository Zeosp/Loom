import Foundation

public struct LoomKeyEntryValue: Equatable {
    public let text: String
    public let selection: Range<Int>

    public init(text: String, selection: Range<Int>) {
        let count = text.count
        self.text = text
        self.selection = min(max(0, selection.lowerBound), count)..<min(max(0, selection.upperBound), count)
    }

    public init(text: String, markers: Value) {
        self.init(text: text, selection: Self.selection(markers))
    }

    public static func selection(_ value: Value) -> Range<Int> {
        guard case let .list(items) = value, let first = items.first?.asInt else { return 0..<0 }
        let last = items.count > 1 ? items[1].asInt ?? first : first
        return min(first, last)..<max(first, last)
    }

    public var selected: String {
        let characters = Array(text)
        guard selection.lowerBound < selection.upperBound, selection.upperBound <= characters.count else { return "" }
        return String(characters[selection])
    }
}
