@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class TimePickerTests: XCTestCase {
    private let size = CGSize(width: 120, height: 60)
    private var seen: [String] = []

    private func open(_ time: String = "[\"hours\": 9, \"minutes\": 5, \"seconds\": nil]", modifier: String = "", keeps: Bool = true) throws -> Screen {
        let screen = try Screen(document: try LoomCompiler.compile("""
        state time = \(time)
        state locked = false
        state saving = false
        on set(t) { time = t }
        on lock(v) { locked = v }
        on save(v) { saving = v }
        VStack(spacing: 0) {
            TimePicker(time: time).frame(width: 120, height: 30).disabled(locked)\(modifier).onChange { \(keeps ? "time = newValue; " : "")emit("time", newValue) }
            Text("Label").frame(width: 120, height: 30)
        }.busy(saving)
        """), title: "", size: size, state: [:])
        seen = []
        screen.emitted = { [unowned self] name, args in
            seen.append(name == "time" ? args.first.map { LoomTimeValue($0).text } ?? "" : name)
            return true
        }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func element(_ screen: Screen, top: CGFloat = 1) throws -> Element {
        try XCTUnwrap(screen.hit(CGPoint(x: 1, y: top)) { $0.kind == .timePicker }).element
    }

    private func picker(_ screen: Screen, top: CGFloat = 1) throws -> TimePicker { TimePicker.of(try element(screen, top: top)) }

    private func fields(_ screen: Screen, top: CGFloat = 1) throws -> [CGRect] {
        let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: try Images(icons: nil, media: nil))
        return try picker(screen, top: top).frames(in: try element(screen, top: top).frame.size, type).fields
    }

    private func press(_ screen: Screen, _ p: CGPoint) {
        screen.down(p, button: 0, clicks: 1, modifiers: 0)
        screen.up(p, button: 0, clicks: 1, modifiers: 0)
    }

    private func focus(_ screen: Screen, _ field: Int) throws {
        let frame = try fields(screen)[field]
        press(screen, CGPoint(x: frame.midX, y: frame.midY))
    }

    private func digit(_ screen: Screen, _ text: String, kind: UInt32 = 0) {
        screen.edit(kind, session: screen.timeSession, range: nil, text: text, selected: nil)
        screen.frame(size, scale: 1, time: 0)
    }

    private func key(_ screen: Screen, _ name: String, modifiers: UInt32 = 0) {
        screen.key(name, modifiers: modifiers)
        screen.frame(size, scale: 1, time: 0)
    }

    private func time(_ h: Int, _ m: Int, _ s: Int? = nil) -> Value { LoomTimeValue(hours: h, minutes: m, seconds: s).value }

    private func set(_ screen: Screen, _ name: String, _ value: Value) {
        screen.send(name, [value])
        screen.frame(size, scale: 1, time: 0)
    }

    func testTheFieldsSitAtTheRightAndSecondsCentreTheMinutes() throws {
        let two = try fields(try open())
        XCTAssertEqual(two.count, 2)
        XCTAssertEqual(two[1].maxX, 120 - 30)
        XCTAssertEqual(two[1].minY, ((30 - two[1].height) / 2).rounded())
        XCTAssertEqual(two[0].width, two[1].width)
        XCTAssertLessThan(two[0].maxX, two[1].minX)
        let three = try fields(try open("[\"hours\": 1, \"minutes\": 2, \"seconds\": 3]"))
        XCTAssertEqual(three.count, 3)
        XCTAssertEqual(three[1].minX, ((120 - three[1].width) / 2).rounded())
        XCTAssertLessThan(three[0].maxX, three[1].minX)
        XCTAssertLessThan(three[1].maxX, three[2].minX)
    }

    func testAPressFocusesTheFieldUnderThePointerAndDigitsEditIt() throws {
        let screen = try open(), state = try picker(screen)
        XCTAssertFalse(screen.editing)
        try focus(screen, 1)
        XCTAssertTrue(screen.editing)
        XCTAssertEqual(state.focused, 1)
        XCTAssertEqual(screen.caret(screen.timeSession, 0..<0), try fields(screen)[1])
        digit(screen, "8")
        XCTAssertEqual(seen, ["09:08"])
        XCTAssertEqual(state.time, LoomTimeValue(hours: 9, minutes: 8))
    }

    func testTypedDigitsReplaceThenAppendAndMoveRight() throws {
        let screen = try open(), state = try picker(screen)
        try focus(screen, 0)
        digit(screen, "1")
        XCTAssertEqual(state.focused, 0)
        digit(screen, "7")
        XCTAssertEqual(state.focused, 1)
        digit(screen, "3")
        digit(screen, "9")
        XCTAssertEqual(state.focused, 0)
        digit(screen, "2")
        digit(screen, "9")
        XCTAssertEqual(state.focused, 1)
        XCTAssertEqual(seen, ["01:05", "17:05", "17:03", "17:39", "02:39", "23:39"])
    }

    func testASecondDigitAfterZeroOrTenReplacesAndStays() throws {
        let screen = try open(), state = try picker(screen)
        try focus(screen, 0)
        digit(screen, "0")
        digit(screen, "4")
        XCTAssertEqual(state.focused, 0)
        key(screen, "right")
        digit(screen, "6")
        digit(screen, "8")
        XCTAssertEqual(state.focused, 0)
        XCTAssertEqual(seen, ["00:05", "04:05", "04:06", "04:59"])
    }

    func testTabRightAndLeftCycleTheFieldsAndShiftTabGoesBack() throws {
        let screen = try open("[\"hours\": 1, \"minutes\": 2, \"seconds\": 3]"), state = try picker(screen)
        try focus(screen, 0)
        var visited: [Int?] = []
        for (name, modifiers) in [("tab", 0), ("right", 0), ("tab", 0), ("left", 0), ("left", 0)] as [(String, UInt32)] {
            key(screen, name, modifiers: modifiers)
            visited.append(state.focused)
        }
        XCTAssertEqual(visited, [1, 2, 0, 2, 1])
        digit(screen, "4")
        XCTAssertEqual(seen, ["01:04:03"])
        visited = []
        for _ in 0..<3 {
            key(screen, "tab", modifiers: 1)
            visited.append(state.focused)
        }
        XCTAssertEqual(visited, [0, 2, 1])
    }

    func testWithoutSecondsLeftFromHoursAndRightFromMinutesWrap() throws {
        let screen = try open(), state = try picker(screen)
        try focus(screen, 0)
        key(screen, "left")
        XCTAssertEqual(state.focused, 1)
        key(screen, "right")
        XCTAssertEqual(state.focused, 0)
    }

    func testOtherKeysAreSwallowedAndEscapeEndsEditing() throws {
        let screen = try open(), state = try picker(screen)
        try focus(screen, 1)
        for name in ["up", "down", "enter", "backspace", "home", "a"] { key(screen, name) }
        XCTAssertEqual(state.focused, 1)
        XCTAssertEqual(seen, [])
        key(screen, "escape")
        XCTAssertFalse(screen.editing)
        XCTAssertNil(state.focused)
        digit(screen, "5")
        XCTAssertEqual(seen, [])
    }

    func testOnlyAPressOnAFieldTakesTheFocus() throws {
        let screen = try open(), frames = try fields(screen)
        press(screen, CGPoint(x: 4, y: 15))
        XCTAssertFalse(screen.editing)
        press(screen, CGPoint(x: 60, y: 45))
        XCTAssertFalse(screen.editing)
        try focus(screen, 1)
        XCTAssertEqual(try picker(screen).focused, 1)
        press(screen, CGPoint(x: (frames[0].maxX + frames[1].minX) / 2, y: 15))
        XCTAssertEqual(try picker(screen).focused, 1)
        press(screen, CGPoint(x: 60, y: 45))
        XCTAssertFalse(screen.editing)
        XCTAssertNil(try picker(screen).focused)
    }

    func testPressingTheFocusedFieldAgainKeepsItsEntry() throws {
        let screen = try open()
        try focus(screen, 0)
        digit(screen, "1")
        try focus(screen, 0)
        digit(screen, "7")
        XCTAssertEqual(seen, ["01:05", "17:05"])
    }

    func testDigitsAppendOnlyToTheUsersOwnEntry() throws {
        let screen = try open(), state = try picker(screen)
        try focus(screen, 0)
        digit(screen, "2")
        set(screen, "set", time(7, 30))
        digit(screen, "1")
        XCTAssertEqual(seen.last, "01:30")
        XCTAssertEqual(state.focused, 0)
        set(screen, "set", time(1, 45))
        digit(screen, "6")
        XCTAssertEqual(seen.last, "16:45")
        XCTAssertEqual(state.focused, 1)
    }

    func testRemovingSecondsStartsFreshInMinutes() throws {
        let screen = try open("[\"hours\": 9, \"minutes\": 5, \"seconds\": 0]"), state = try picker(screen)
        try focus(screen, 2)
        digit(screen, "2")
        set(screen, "set", time(9, 5))
        XCTAssertEqual(state.focused, 1)
        digit(screen, "3")
        XCTAssertEqual(seen, ["09:05:02", "09:03"])
        XCTAssertEqual(state.focused, 1)
    }

    func testThePickerAlwaysShowsTheScreensTime() throws {
        let screen = try open(keeps: false), state = try picker(screen)
        set(screen, "set", time(18, 45, 30))
        XCTAssertEqual(state.time, LoomTimeValue(hours: 18, minutes: 45, seconds: 30))
        try focus(screen, 0)
        screen.edit(0, session: screen.timeSession, range: nil, text: "2", selected: nil)
        XCTAssertEqual(state.time, LoomTimeValue(hours: 2, minutes: 45, seconds: 30))
        XCTAssertEqual(seen, ["02:45:30"])
        screen.frame(size, scale: 1, time: 0)
        XCTAssertEqual(state.time, LoomTimeValue(hours: 18, minutes: 45, seconds: 30))
    }

    func testSeveralDigitsInOneEditAreTypedInOrderAndOthersAreIgnored() throws {
        let screen = try open()
        try focus(screen, 0)
        digit(screen, "1x2")
        XCTAssertEqual(seen, ["01:05", "12:05"])
        digit(screen, "٣", kind: 0)
        digit(screen, "7", kind: 1)
        digit(screen, "", kind: 2)
        XCTAssertEqual(seen.count, 2)
    }

    func testADisabledPickerIgnoresThePointerAndEndsEditing() throws {
        let screen = try open(modifier: ".onTap { emit(\"tap\") }.disabled(true)")
        try focus(screen, 0)
        XCTAssertFalse(screen.editing)
        XCTAssertEqual(seen, [])
        let live = try open(modifier: ".onTap { emit(\"tap\") }"), state = try picker(live)
        try focus(live, 0)
        digit(live, "4")
        set(live, "lock", .bool(true))
        XCTAssertFalse(live.editing)
        XCTAssertNil(state.focused)
        try focus(live, 1)
        digit(live, "5")
        XCTAssertFalse(live.editing)
        XCTAssertEqual(seen, ["04:05"])
        set(live, "lock", .bool(false))
        try focus(live, 1)
        digit(live, "5")
        XCTAssertEqual(seen, ["04:05", "04:05"])
    }

    func testAPickerDoesNotFireTaps() throws {
        let screen = try open(modifier: ".onTap { emit(\"tap\") }")
        press(screen, CGPoint(x: 4, y: 15))
        try focus(screen, 0)
        XCTAssertEqual(seen, [])
    }

    func testABusyViewTakesOnlyTabAndEscape() throws {
        let screen = try open(), state = try picker(screen)
        try focus(screen, 0)
        set(screen, "save", .bool(true))
        XCTAssertTrue(screen.editing)
        digit(screen, "7")
        key(screen, "right")
        XCTAssertEqual(state.focused, 0)
        key(screen, "tab")
        XCTAssertEqual(state.focused, 1)
        XCTAssertEqual(seen, [])
        key(screen, "escape")
        XCTAssertFalse(screen.editing)
    }

    func testARemovedPickerEndsEditing() throws {
        let screen = try Screen(document: try LoomCompiler.compile("""
        state shown = true
        on hide() { shown = false }
        VStack(spacing: 0) { if shown { TimePicker(time: ["hours": 9, "minutes": 5]).frame(width: 120, height: 30) }; Text("Label").frame(width: 120, height: 30) }
        """), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        try focus(screen, 0)
        XCTAssertTrue(screen.editing)
        screen.send("hide")
        screen.frame(size, scale: 1, time: 0)
        XCTAssertFalse(screen.editing)
    }

    func testAPressTakesTheFocusFromATextField() throws {
        let screen = try Screen(document: try LoomCompiler.compile("""
        state name = ""
        VStack(spacing: 0) {
            TextField("Name", text: $name).id("name").frame(width: 120, height: 30)
            TimePicker(time: ["hours": 9, "minutes": 5]).frame(width: 120, height: 30)
        }
        """), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        XCTAssertTrue(screen.focus(on: "name"))
        let frames = try fields(screen, top: 31)
        press(screen, CGPoint(x: frames[0].midX, y: frames[0].midY + 30))
        XCTAssertNil(screen.accessNodes().first(where: \.focused))
        XCTAssertTrue(screen.editing)
        XCTAssertTrue(screen.focus(on: "name"))
        XCTAssertNil(try picker(screen, top: 31).focused)
    }

    func testAPressOnThePickerStopsAParentDrag() throws {
        let screen = try Screen(document: try LoomCompiler.compile("""
        VStack(spacing: 0) {
            TimePicker(time: ["hours": 9, "minutes": 5]).frame(width: 120, height: 30)
            Text("Label").frame(width: 120, height: 30)
        }.onDrag { emit("drag", ended) }
        """), title: "", size: size, state: [:])
        screen.emitted = { [unowned self] name, _ in
            seen.append(name)
            return true
        }
        seen = []
        screen.frame(size, scale: 1, time: 0)
        let frame = try fields(screen)[0], start = CGPoint(x: frame.midX, y: frame.midY)
        screen.down(start, button: 0, clicks: 1, modifiers: 0)
        screen.move(CGPoint(x: start.x + 40, y: start.y + 20), held: true)
        screen.up(CGPoint(x: start.x + 40, y: start.y + 20), button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(seen, [])
        screen.down(CGPoint(x: 60, y: 45), button: 0, clicks: 1, modifiers: 0)
        screen.move(CGPoint(x: 100, y: 55), held: true)
        screen.up(CGPoint(x: 100, y: 55), button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(seen, ["drag", "drag"])
    }
}
