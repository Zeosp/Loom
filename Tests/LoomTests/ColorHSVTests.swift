import XCTest
@testable import LoomCore

final class ColorHSVTests: XCTestCase {
    func testHexFormatting() {
        XCTAssertEqual(LoomHSV(hue: 0, saturation: 0, brightness: 0).hex, "#000000")
        XCTAssertEqual(LoomHSV(hue: 0, saturation: 0, brightness: 1).hex, "#ffffff")
        XCTAssertEqual(LoomHSV(hue: 0, saturation: 1, brightness: 1).hex, "#ff0000")
        XCTAssertEqual(LoomHSV(hue: 1.0 / 3.0, saturation: 1, brightness: 1).hex, "#00ff00")
        XCTAssertEqual(LoomHSV(hue: 2.0 / 3.0, saturation: 1, brightness: 1).hex, "#0000ff")
        XCTAssertEqual(LoomHSV(hue: 0.5, saturation: 0.5, brightness: 0.8).hex, "#66cccc")
    }

    func testParsingKeepsTheSixLeadingDigits() throws {
        let blue = try XCTUnwrap(LoomHSV(hex: "#2481cc"))
        XCTAssertEqual(blue.hue, ((36.0 - 129) / 168 + 4) / 6, accuracy: 1e-9)
        XCTAssertEqual(blue.saturation, 1 - 36.0 / 204, accuracy: 1e-9)
        XCTAssertEqual(blue.brightness, 204.0 / 255, accuracy: 1e-9)
        XCTAssertEqual(blue.hex, "#2481cc")
        XCTAssertEqual(LoomHSV(hex: "2481cc80"), blue)
        XCTAssertEqual(try XCTUnwrap(LoomHSV(hex: "#ff0000")), LoomHSV(hue: 0, saturation: 1, brightness: 1))
        XCTAssertEqual(try XCTUnwrap(LoomHSV(hex: "#ff0080")).hue, 1 - (128.0 / 255) / 6, accuracy: 1e-9)
        XCTAssertNil(LoomHSV(hex: "#fff"))
        XCTAssertNil(LoomHSV(hex: "zzzzzz"))
    }

    func testGreysHaveNoHueOrSaturation() throws {
        XCTAssertEqual(try XCTUnwrap(LoomHSV(hex: "#000000")), LoomHSV(hue: 0, saturation: 0, brightness: 0))
        XCTAssertEqual(try XCTUnwrap(LoomHSV(hex: "#808080")).saturation, 0)
        XCTAssertEqual(LoomHSV.rgb("#808080"), 0x808080)
    }

    func testRoundTripOverTheCube() throws {
        for r in stride(from: 0, through: 255, by: 15) {
            for g in stride(from: 0, through: 255, by: 15) {
                for b in stride(from: 0, through: 255, by: 15) {
                    let hex = loomFormatRGBHex(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255)
                    XCTAssertEqual(try XCTUnwrap(LoomHSV(hex: hex)).hex, hex)
                }
            }
        }
    }

    func testGeometryFollowsTheCanonicalSize() {
        let geometry = ColorPickerGeometry(CGSize(width: 350, height: 122))
        XCTAssertEqual(geometry.colorHeight, 82)
        XCTAssertEqual(geometry.barFrame, CGRect(x: 42, y: 82, width: 266, height: 29))
        let hsv = LoomHSV(hue: 0.5, saturation: 0.5, brightness: 0.25)
        XCTAssertEqual(geometry.knobOrigin(hsv), CGPoint(x: 152.5, y: 18.5))
        XCTAssertEqual(geometry.pointerFrame(hsv), CGRect(x: 42 - 6 + 266 * 0.75, y: 76, width: 12, height: 42))
        XCTAssertEqual(geometry.knobOrigin(LoomHSV(hue: 0, saturation: 1, brightness: 1)), .zero)
        XCTAssertEqual(geometry.knobOrigin(LoomHSV(hue: 1, saturation: 0, brightness: 1)), CGPoint(x: 305, y: 37))
    }

    func testPartsAreChosenByTheBarAndThePointer() {
        let geometry = ColorPickerGeometry(CGSize(width: 350, height: 122))
        let hsv = LoomHSV(hue: 0, saturation: 1, brightness: 1)
        XCTAssertEqual(geometry.part(at: CGPoint(x: 100, y: 90), hsv), .brightness)
        XCTAssertEqual(geometry.part(at: CGPoint(x: 100, y: 81), hsv), .color)
        XCTAssertEqual(geometry.part(at: CGPoint(x: 10, y: 90), hsv), .color)
        XCTAssertEqual(geometry.part(at: CGPoint(x: 38, y: 90), hsv), .brightness)
    }

    func testPickingClampsAndKeepsTheOtherChannels() {
        let geometry = ColorPickerGeometry(CGSize(width: 350, height: 122))
        let start = LoomHSV(hue: 0.2, saturation: 0.3, brightness: 0.4)
        let color = geometry.pick(start, .color, at: CGPoint(x: 175, y: 41), clampX: false)
        XCTAssertEqual(color, LoomHSV(hue: 0.5, saturation: 0.5, brightness: 0.4))
        XCTAssertEqual(geometry.pick(start, .color, at: CGPoint(x: -20, y: 500), clampX: false), LoomHSV(hue: 0, saturation: 0, brightness: 0.4))
        XCTAssertEqual(geometry.pick(start, .color, at: CGPoint(x: -20, y: 0), clampX: true).hue, 1.0 / 350)
        XCTAssertEqual(geometry.pick(start, .color, at: CGPoint(x: 900, y: 0), clampX: true).hue, 1)
        let bar = geometry.pick(start, .brightness, at: CGPoint(x: 42 + 133, y: 0), clampX: true)
        XCTAssertEqual(bar, LoomHSV(hue: 0.2, saturation: 0.3, brightness: 0.5))
        XCTAssertEqual(geometry.pick(start, .brightness, at: CGPoint(x: 0, y: 0), clampX: true).brightness, 1)
        XCTAssertEqual(geometry.pick(start, .brightness, at: CGPoint(x: 999, y: 0), clampX: true).brightness, 0)
    }
}
