@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class ColorPickerTests: XCTestCase {
    private let base = LoomHSV(hex: "#2481cc")!
    private var events: [String] = []

    override func setUp() {
        events = []
    }

    private func open(_ modifier: String = "", extra: String = "", height: CGFloat = 122) throws -> Screen {
        let document = try LoomCompiler.compile("""
        state color = "#2481cc"
        VStack(spacing: 0) {
            ColorPicker(color: color).frame(width: 350, height: 122)\(modifier).onChange { color = newValue; emit("color", newValue) }
            \(extra)
        }
        """)
        let size = CGSize(width: 350, height: height)
        let screen = try Screen(document: document, title: "", size: size, state: [:])
        screen.emitted = { [weak self] name, args in
            self?.events.append(([name] + args.map(\.text)).joined(separator: " "))
            return true
        }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func hex(_ hue: CGFloat? = nil, _ saturation: CGFloat? = nil, _ brightness: CGFloat? = nil) -> String {
        "color " + LoomHSV(hue: hue ?? base.hue, saturation: saturation ?? base.saturation, brightness: brightness ?? base.brightness).hex
    }

    private func press(_ screen: Screen, _ p: CGPoint) {
        screen.down(p, button: 0, clicks: 1, modifiers: 0)
    }

    private func release(_ screen: Screen, _ p: CGPoint) {
        screen.up(p, button: 0, clicks: 1, modifiers: 0)
    }

    private func frame(_ screen: Screen, height: CGFloat = 122) {
        screen.frame(CGSize(width: 350, height: height), scale: 1, time: 0)
    }

    func testPressOnThePlanePicksHueAndSaturationAndReleaseRepeatsIt() throws {
        let screen = try open()
        press(screen, CGPoint(x: 175, y: 41))
        release(screen, CGPoint(x: 175, y: 41))
        XCTAssertEqual(events, [hex(0.5, 0.5), hex(0.5, 0.5)])
    }

    func testDraggingKeepsTrackingOutsideTheElementAndClampsTheHue() throws {
        let screen = try open()
        press(screen, CGPoint(x: 100, y: 40))
        events = []
        screen.move(CGPoint(x: 900, y: -50), held: true)
        screen.move(CGPoint(x: 950, y: -80), held: true)
        release(screen, CGPoint(x: 950, y: -80))
        XCTAssertEqual(events, [hex(1, 1), hex(1, 1)])
    }

    func testDraggingTheBarChangesOnlyTheBrightness() throws {
        let screen = try open()
        press(screen, CGPoint(x: 42 + 133, y: 95))
        screen.move(CGPoint(x: 42 + 266, y: 300), held: true)
        screen.move(CGPoint(x: 5000, y: 0), held: true)
        release(screen, CGPoint(x: 5000, y: 0))
        XCTAssertEqual(events, [hex(nil, nil, 0.5), hex(nil, nil, 0), hex(nil, nil, 0)])
    }

    func testTheHueSurvivesGoingThroughBlack() throws {
        let screen = try open()
        press(screen, CGPoint(x: 42 + 133, y: 95))
        screen.move(CGPoint(x: 5000, y: 95), held: true)
        release(screen, CGPoint(x: 5000, y: 95))
        XCTAssertEqual(events, [hex(nil, nil, 0.5), "color #000000", "color #000000"])
        events = []
        frame(screen)
        press(screen, CGPoint(x: 42 + 133, y: 95))
        release(screen, CGPoint(x: 42 + 133, y: 95))
        XCTAssertEqual(events, [hex(nil, nil, 0.5), hex(nil, nil, 0.5)])
    }

    func testAnOutsideChangeIsReadBetweenFrames() throws {
        let screen = try open(extra: "Button(\"Green\").fillWidth().height(40).onTap { color = \"#00ff00\" }", height: 162)
        press(screen, CGPoint(x: 20, y: 140))
        release(screen, CGPoint(x: 20, y: 140))
        frame(screen, height: 162)
        events = []
        press(screen, CGPoint(x: 175, y: 0))
        release(screen, CGPoint(x: 175, y: 0))
        XCTAssertEqual(events, [hex(0.5, 1, 1), hex(0.5, 1, 1)])
    }

    func testADisabledPickerIgnoresThePointer() throws {
        let screen = try open(".disabled(true)")
        press(screen, CGPoint(x: 175, y: 41))
        screen.move(CGPoint(x: 10, y: 10), held: true)
        release(screen, CGPoint(x: 10, y: 10))
        XCTAssertEqual(events, [])
    }

    func testAPickerDoesNotFireTapsAndAnEmptyReleaseIsSilent() throws {
        let screen = try open(".onTap { emit(\"tap\") }")
        release(screen, CGPoint(x: 10, y: 10))
        press(screen, CGPoint(x: 10, y: 10))
        release(screen, CGPoint(x: 10, y: 10))
        XCTAssertEqual(events.filter { $0 == "tap" }, [])
        XCTAssertEqual(events.count, 2)
    }
}
