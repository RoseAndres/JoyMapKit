import XCTest
@testable import JoyMapKitCore

final class LayerTapTests: XCTestCase {
    private var engine: MappingEngine!
    private var dispatcher: MockActionDispatcher!
    private var clock: TimeInterval = 100
    private let controller = ControllerHandle(vendorName: "Test", controllerType: .generic)

    private let backspace = ActionConfig.keyPress(.init(keyCode: 51))
    private let moveLeft = ActionConfig.keyPress(.init(keyCode: 123, modifiers: [.control, .option, .command, .shift]))
    private let tab = ActionConfig.keyPress(.init(keyCode: 48))

    override func setUp() {
        super.setUp()
        dispatcher = MockActionDispatcher()
        engine = MappingEngine(actionDispatcher: dispatcher)
        engine.now = { [unowned self] in self.clock }
    }

    private func layer(tap: ActionConfig?, termMs: Int? = nil) -> LayerConfig {
        LayerConfig(
            name: "square",
            activator: .single("Button X"),
            bindings: [BindingConfig(input: .single("Left Shoulder"), action: moveLeft)],
            tapAction: tap,
            tapTermMs: termMs
        )
    }

    private func activate(_ layers: [LayerConfig], bindings: [BindingConfig] = []) {
        engine.setProfile(Profile(name: "test", bindings: bindings, layers: layers))
    }

    private func input(_ element: String, _ value: Float) {
        engine.handleInput(elementName: element, value: value, from: controller)
    }

    private func advance(ms: Double) { clock += ms / 1000 }

    private var sent: [(ActionConfig, Bool)] { dispatcher.dispatchedActions.map { ($0.action, $0.pressed) } }

    func testQuickTapSendsTapAction() {
        activate([layer(tap: backspace)])
        input("Button X", 1)
        advance(ms: 120)
        input("Button X", 0)
        XCTAssertEqual(sent.map(\.0), [backspace, backspace])
        XCTAssertEqual(sent.map(\.1), [true, false])
    }

    func testHoldingPastTapTermSendsNothing() {
        activate([layer(tap: backspace)])
        input("Button X", 1)
        advance(ms: 250)
        input("Button X", 0)
        XCTAssertTrue(sent.isEmpty)
    }

    func testUsingTheLayerCancelsTheTap() {
        activate([layer(tap: backspace)])
        input("Button X", 1)
        input("Left Shoulder", 1)
        input("Left Shoulder", 0)
        input("Button X", 0)
        XCTAssertEqual(sent.map(\.0), [moveLeft, moveLeft], "only the layer binding fires")
    }

    func testPressingAnUnboundButtonAlsoCancelsTheTap() {
        activate([layer(tap: backspace)])
        input("Button X", 1)
        input("Button B", 1)
        input("Button B", 0)
        input("Button X", 0)
        XCTAssertTrue(sent.isEmpty)
    }

    func testLayerStillActivatesImmediatelyWhenItHasATapAction() {
        activate([layer(tap: backspace)])
        input("Button X", 1)
        input("Left Shoulder", 1)
        XCTAssertEqual(sent.first?.0, moveLeft)
        XCTAssertEqual(sent.first?.1, true)
    }

    func testRepeatedPressReportsFromTheActivatorKeepTheTap() {
        activate([layer(tap: backspace)])
        input("Button X", 0.6)
        advance(ms: 50)
        input("Button X", 1)
        advance(ms: 50)
        input("Button X", 0)
        XCTAssertEqual(sent.map(\.0), [backspace, backspace])
    }

    func testPressingAnotherLayerActivatorCancelsTheTap() {
        let other = LayerConfig(name: "triangle", activator: .single("Button Y"), bindings: [])
        activate([layer(tap: backspace), other])
        input("Button X", 1)
        input("Button Y", 1)
        input("Button Y", 0)
        input("Button X", 0)
        XCTAssertTrue(sent.isEmpty)
    }

    func testCustomTapTerm() {
        activate([layer(tap: backspace, termMs: 400)])
        input("Button X", 1)
        advance(ms: 350)
        input("Button X", 0)
        XCTAssertEqual(sent.map(\.0), [backspace, backspace])
    }

    func testLayerWithoutTapActionSendsNothingOnRelease() {
        activate([layer(tap: nil)], bindings: [BindingConfig(input: .single("Button X"), action: tab)])
        input("Button X", 1)
        input("Button X", 0)
        XCTAssertTrue(sent.isEmpty, "the activator stays a pure layer key, as before")
    }

    func testProfileSwitchClearsPendingTap() {
        activate([layer(tap: backspace)])
        input("Button X", 1)
        activate([layer(tap: backspace)])
        input("Button X", 0)
        XCTAssertTrue(sent.isEmpty)
    }

    func testLayerWithoutTapFieldsDecodes() throws {
        let json = #"{"name":"square","activator":{"type":"single","element":"Button X"},"bindings":[]}"#
        let decoded = try JSONDecoder().decode(LayerConfig.self, from: Data(json.utf8))
        XCTAssertNil(decoded.tapAction)
        XCTAssertNil(decoded.tapTermMs)
    }

    func testTapFieldsRoundTrip() throws {
        let original = layer(tap: backspace, termMs: 180)
        let decoded = try JSONDecoder().decode(LayerConfig.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(decoded, original)
    }
}
