@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class KeyEntryTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)
    private let inside = CGPoint(x: 30, y: 40)
    private var seen: [String] = []
    private var records: [[String: Value]] = []
    private var copied: [String] = []

    private func describe(_ fields: [String: Value]) -> String {
        let kind = fields["kind"]?.text ?? ""
        switch kind {
        case "insert", "paste", "set": return kind + ":" + (fields["text"]?.text ?? "")
        case "command": return (fields["name"]?.text ?? "") + (fields["shift"]?.isTruthy == true ? "+shift" : "")
        case "focus": return fields["focused"]?.isTruthy == true ? "focus" : "blur"
        default: return kind
        }
    }

    private func open(text: String = "12.5", selection: String = "[4, 4]") throws -> Screen {
        let screen = try Screen(document: try LoomCompiler.compile("""
        state text = "\(text)"
        state sel = \(selection)
        state locked = false
        state saving = false
        state shown = true
        on lock(v) { locked = v }
        on save(v) { saving = v }
        on hide() { shown = false }
        on write(t, a, b) { text = t; sel = [a, b] }
        VStack(spacing: 0) {
            TextField("Before").id("before").frame(width: 200, height: 30)
            ZStack {
                Text(text)
                if shown {
                    KeyEntry(text: text, selection: sel).fillWidth().fillHeight().id("entry").disabled(locked)
                        .accessibility(label: "Amount", value: text + " TON")
                        .onChange { emit("edit", newValue) }.onTap { emit("submit") }
                }
            }.frame(width: 200, height: 40)
            TextField("After").id("after").frame(width: 200, height: 30)
        }.busy(saving)
        """), title: "", size: size, state: [:])
        seen = []
        records = []
        screen.emitted = { [unowned self] name, args in
            if name == "edit", let fields = args.first?.fields {
                records.append(fields)
                seen.append(describe(fields))
            } else {
                seen.append(name)
            }
            return true
        }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func frame(_ screen: Screen) {
        screen.frame(size, scale: 1, time: 0)
    }

    private func press(_ screen: Screen, _ p: CGPoint? = nil) {
        screen.down(p ?? inside, button: 0, clicks: 1, modifiers: 0)
        screen.up(p ?? inside, button: 0, clicks: 1, modifiers: 0)
    }

    private func focused(_ screen: Screen) -> Screen {
        press(screen)
        seen = []
        records = []
        return screen
    }

    private func entry(_ screen: Screen) throws -> KeyEntry {
        KeyEntry.of(try XCTUnwrap(screen.hit(inside) { $0.kind == .keyEntry }).element)
    }

    private func capture() {
        copied = []
        let saved = Screen.copy
        Screen.copy = { [unowned self] text in
            copied.append(text)
            return true
        }
        addTeardownBlock { Screen.copy = saved }
    }

    func testAPressFocusesTheEntryAndReportsTheClick() throws {
        let screen = try open()
        XCTAssertFalse(screen.editing)
        screen.down(inside, button: 0, clicks: 2, modifiers: 1)
        XCTAssertTrue(screen.editing)
        XCTAssertFalse(screen.takesEscape)
        XCTAssertNotEqual(screen.keySession, 0)
        screen.up(inside, button: 0, clicks: 2, modifiers: 1)
        press(screen)
        XCTAssertEqual(seen, ["focus", "click", "click"])
        let clicks = records.filter { $0["kind"]?.text == "click" }
        XCTAssertEqual(clicks.map { $0["wasFocused"]?.isTruthy }, [false, true])
        XCTAssertEqual(clicks.map { $0["clicks"]?.asInt }, [2, 1])
        XCTAssertEqual(clicks.map { $0["shift"]?.isTruthy }, [true, false])
        XCTAssertEqual(clicks.first?["x"]?.asDouble, 30)
        XCTAssertEqual(clicks.first?["y"]?.asDouble, 10)
    }

    func testAPressElsewhereEndsTheFocus() throws {
        let screen = focused(try open())
        press(screen, CGPoint(x: 30, y: 10))
        XCTAssertEqual(seen, ["blur"])
        XCTAssertEqual(screen.keySession, 0)
        XCTAssertEqual(screen.accessNodes().first(where: \.focused)?.label, "Before")
    }

    func testADragReportsItsPointUntilTheRelease() throws {
        let screen = try open()
        screen.down(CGPoint(x: 20, y: 40), button: 0, clicks: 1, modifiers: 0)
        screen.move(CGPoint(x: 60, y: 40), held: true)
        screen.move(CGPoint(x: 260, y: 40), held: true, modifiers: 1)
        screen.up(CGPoint(x: 260, y: 40), button: 0, clicks: 1, modifiers: 0)
        screen.move(CGPoint(x: 90, y: 40), held: true)
        XCTAssertEqual(seen, ["focus", "click", "drag", "drag"])
        let drags = records.filter { $0["kind"]?.text == "drag" }
        XCTAssertEqual(drags.map { $0["x"]?.asDouble }, [60, 260])
        XCTAssertEqual(drags.map { $0["shift"]?.isTruthy }, [false, true])
        XCTAssertEqual(drags.map { $0["wasFocused"]?.isTruthy }, [true, true])
    }

    func testTypedCharactersAndEditingKeysArriveAsRecords() throws {
        let screen = focused(try open())
        screen.type("1")
        screen.type(".")
        screen.edit(4, session: screen.keySession, range: nil, text: "12.5", selected: nil)
        screen.edit(0, session: screen.keySession, range: nil, text: ",", selected: nil)
        screen.edit(1, session: screen.keySession, range: nil, text: "x", selected: nil)
        screen.edit(0, session: screen.keySession + 1, range: nil, text: "y", selected: nil)
        let keys: [(String, UInt32)] = [("backspace", 0), ("delete", 0), ("left", 0), ("right", 0), ("left", 1), ("home", 0), ("end", 0), ("end", 1), ("up", 0), ("down", 0),
                                        ("left", 4), ("right", 16), ("backspace", 4), ("delete", 16), ("home", 17), ("pageup", 0), ("escape", 0), ("z", 16)]
        for (name, modifiers) in keys { screen.key(name, modifiers: modifiers) }
        XCTAssertEqual(seen, [
            "insert:1", "insert:.", "paste:12.5", "insert:,",
            "deleteBackward", "deleteForward", "left", "right", "left+shift", "home", "end", "end+shift", "home", "end",
            "home", "end", "deleteToStart", "deleteToEnd", "home+shift",
        ])
        XCTAssertTrue(screen.editing)
    }

    func testReturnSubmitsAndSelectAllIsACommand() throws {
        let screen = focused(try open())
        screen.key("enter", modifiers: 0)
        screen.key("a", modifiers: 16)
        XCTAssertEqual(seen, ["submit", "selectAll"])
        let empty = focused(try open(text: ""))
        empty.key("a", modifiers: 16)
        XCTAssertEqual(seen, [])
    }

    func testTabMovesFocusInDocumentOrder() throws {
        let screen = focused(try open())
        screen.key("tab", modifiers: 0)
        XCTAssertEqual(seen, ["blur"])
        XCTAssertEqual(screen.accessNodes().first(where: \.focused)?.label, "After")
        screen.key("tab", modifiers: 1)
        XCTAssertEqual(seen, ["blur", "focus"])
        XCTAssertEqual(screen.accessNodes().first(where: \.focused)?.label, "Amount")
        screen.key("tab", modifiers: 1)
        XCTAssertEqual(seen, ["blur", "focus", "blur"])
        XCTAssertEqual(screen.accessNodes().first(where: \.focused)?.label, "Before")
        screen.key("tab", modifiers: 0)
        XCTAssertEqual(seen, ["blur", "focus", "blur", "focus"])
        XCTAssertTrue(screen.editing)
    }

    func testCopyAndCutTakeTheSelectionAndPasteSendsTheText() throws {
        capture()
        let screen = focused(try open(text: "1234.5", selection: "[3, 1]"))
        screen.key("c", modifiers: 16)
        XCTAssertEqual(copied, ["23"])
        XCTAssertEqual(seen, [])
        screen.key("x", modifiers: 16)
        screen.edit(4, session: screen.keySession, range: nil, text: "7", selected: nil)
        XCTAssertEqual(copied, ["23", "23"])
        XCTAssertEqual(seen, ["cut", "paste:7"])
        screen.send("write", [.string("9.75"), .int(0), .int(4)])
        frame(screen)
        screen.key("c", modifiers: 16)
        XCTAssertEqual(copied.last, "9.75")
        screen.send("write", [.string("9.75"), .int(2), .int(2)])
        frame(screen)
        screen.key("c", modifiers: 16)
        screen.key("x", modifiers: 16)
        XCTAssertEqual(copied.count, 3)
        XCTAssertEqual(seen, ["cut", "paste:7"])
    }

    func testTheEntryReadsTheCurrentTextAndSelection() throws {
        let screen = try open(text: "12.5", selection: "[1, 9]")
        XCTAssertEqual(try entry(screen).value.selection, 1..<4)
        screen.send("write", [.string("9"), .int(5), .int(-2)])
        frame(screen)
        XCTAssertEqual(try entry(screen).value.text, "9")
        XCTAssertEqual(try entry(screen).value.selection, 0..<1)
        XCTAssertEqual(try entry(screen).value.selected, "9")
    }

    func testADisabledEntryFocusesButIgnoresEdits() throws {
        capture()
        let screen = try open(text: "1234.5", selection: "[1, 3]")
        screen.send("lock", [.bool(true)])
        frame(screen)
        screen.down(inside, button: 0, clicks: 1, modifiers: 0)
        screen.move(CGPoint(x: 90, y: 40), held: true)
        screen.up(inside, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(seen, ["focus"])
        XCTAssertTrue(screen.editing)
        screen.type("1")
        for name in ["backspace", "delete", "left", "home", "enter", "x"] { screen.key(name, modifiers: 0) }
        screen.key("a", modifiers: 16)
        XCTAssertEqual(seen, ["focus"])
        screen.key("c", modifiers: 16)
        XCTAssertEqual(copied, ["23"])
        let node = try XCTUnwrap(screen.accessNodes().first { $0.label == "Amount" })
        XCTAssertFalse(node.enabled)
        XCTAssertTrue(node.allowed.isDisjoint(with: [.focus, .edit, .press]))
        screen.perform(node, .edit, value: .nan, text: "5")
        XCTAssertFalse(screen.focus(on: "entry"))
        XCTAssertEqual(seen, ["focus"])
        screen.key("tab", modifiers: 0)
        XCTAssertEqual(seen, ["focus", "blur"])
    }

    func testABusyViewIgnoresInputAndPresses() throws {
        let screen = focused(try open())
        screen.send("save", [.bool(true)])
        frame(screen)
        screen.type("1")
        for name in ["backspace", "left", "enter", "x"] { screen.key(name, modifiers: 0) }
        screen.key("a", modifiers: 16)
        XCTAssertEqual(seen, [])
        screen.key("tab", modifiers: 1)
        XCTAssertEqual(seen, ["blur"])
        press(screen)
        XCTAssertEqual(seen, ["blur"])
        XCTAssertFalse(screen.editing)
    }

    func testARemovedEntryDropsItsFocusWithoutARecord() throws {
        let screen = try open()
        screen.down(inside, button: 0, clicks: 1, modifiers: 0)
        screen.send("hide")
        frame(screen)
        XCTAssertFalse(screen.editing)
        XCTAssertEqual(screen.keySession, 0)
        screen.move(CGPoint(x: 90, y: 40), held: true)
        screen.up(inside, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(seen, ["focus", "click"])
    }

    func testTheHostCanFocusTheEntryByItsId() throws {
        let screen = try open()
        XCTAssertTrue(screen.focus(on: "entry"))
        XCTAssertTrue(screen.focus(on: "entry"))
        XCTAssertEqual(seen, ["focus"])
        XCTAssertTrue(screen.focus(on: "after"))
        XCTAssertEqual(seen, ["focus", "blur"])
        XCTAssertTrue(screen.focus(on: "entry"))
        XCTAssertEqual(seen, ["focus", "blur", "focus"])
        XCTAssertFalse(screen.focus(on: "nothing"))
    }

    func testAScreenReaderSeesATextFieldAndCanSetItsValue() throws {
        let screen = try open(text: "1234.5")
        var node = try XCTUnwrap(screen.accessNodes().first { $0.label == "Amount" })
        XCTAssertEqual(node.role, .field)
        XCTAssertEqual(node.value, "1234.5 TON")
        XCTAssertEqual(node.frame, CGRect(x: 0, y: 30, width: 200, height: 40))
        XCTAssertTrue(node.enabled)
        XCTAssertFalse(node.focused)
        XCTAssertTrue(node.allowed.isSuperset(of: [.focus, .edit]))
        XCTAssertFalse(node.allowed.contains(.press))
        screen.perform(node, .focus, value: 0, text: "")
        node = try XCTUnwrap(screen.accessNodes().first { $0.label == "Amount" })
        XCTAssertTrue(node.focused)
        screen.perform(node, .edit, value: .nan, text: "7")
        XCTAssertEqual(seen, ["focus", "set:7"])
    }

    func testWithoutASpokenValueTheTextIsRead() throws {
        let screen = try Screen(document: try LoomCompiler.compile("""
        KeyEntry(text: "42", selection: [0, 0]).frame(width: 100, height: 30)
        """), title: "", size: size, state: [:])
        screen.frame(size, scale: 1, time: 0)
        let node = try XCTUnwrap(screen.accessNodes().first)
        XCTAssertEqual(node.role, .field)
        XCTAssertEqual(node.value, "42")
        XCTAssertEqual(node.label, "")
    }

    func testTheKeysMapToTheCommandsOfMacOS() {
        XCTAssertEqual(KeyEntry.command("left", modifiers: 0)?.name, "left")
        XCTAssertEqual(KeyEntry.command("right", modifiers: 1)?.shift, true)
        XCTAssertEqual(KeyEntry.command("left", modifiers: 4)?.name, "home")
        XCTAssertEqual(KeyEntry.command("right", modifiers: 16)?.name, "end")
        XCTAssertEqual(KeyEntry.command("backspace", modifiers: 1)?.shift, false)
        XCTAssertEqual(KeyEntry.command("backspace", modifiers: 16)?.name, "deleteToStart")
        XCTAssertEqual(KeyEntry.command("delete", modifiers: 4)?.name, "deleteToEnd")
        XCTAssertEqual(KeyEntry.command("up", modifiers: 0)?.name, "home")
        XCTAssertEqual(KeyEntry.command("down", modifiers: 1)?.name, "end")
        XCTAssertNil(KeyEntry.command("pagedown", modifiers: 0))
        XCTAssertNil(KeyEntry.command("tab", modifiers: 0))
    }
}
