import XCTest
@testable import JoyMapKitCore

final class LayerTapRepeatTests: XCTestCase {
    private var engine: MappingEngine!
    private var dispatcher: MockActionDispatcher!
    private var clock: TimeInterval = 100
    private let controller = ControllerHandle(vendorName: "Test", controllerType: .generic)

    private let backspace = ActionConfig.keyPress(.init(keyCode: 51))
    private let moveLeft = ActionConfig.keyPress(.init(keyCode: 123, modifiers: [.control, .option, .command, .shift]))
    private let shiftTab = ActionConfig.keyPress(.init(keyCode: 48, modifiers: [.shift]))

    override func setUp() {
        super.setUp()
        dispatcher = MockActionDispatcher()
        engine = MappingEngine(actionDispatcher: dispatcher)
        engine.now = { [unowned self] in self.clock }
    }

    override func tearDown() {
        engine.releaseAllHeldKeys()
        super.tearDown()
    }

    private func activate(repeat config: TapRepeatConfig?) {
        engine.setProfile(Profile(
            name: "test",
            bindings: [BindingConfig(input: .single("Left Shoulder"), action: shiftTab)],
            layers: [LayerConfig(
                name: "square",
                activator: .single("Button X"),
                bindings: [BindingConfig(input: .single("Left Shoulder"), action: moveLeft)],
                tapAction: backspace,
                tapRepeat: config
            )]
        ))
    }

    private func input(_ element: String, _ value: Float) {
        engine.handleInput(elementName: element, value: value, from: controller)
    }

    private func advance(ms: Double) { clock += ms / 1000 }
    private func runLoop(ms: Double) { RunLoop.current.run(until: Date().addingTimeInterval(ms / 1000)) }

    private func tap() {
        input("Button X", 1)
        advance(ms: 80)
        input("Button X", 0)
    }

    private var sent: [(ActionConfig, Bool)] { dispatcher.dispatchedActions.map { ($0.action, $0.pressed) } }
    private func count(_ action: ActionConfig, pressed: Bool) -> Int {
        sent.filter { $0.0 == action && $0.1 == pressed }.count
    }

    func testTapThenHoldPressesImmediatelyAndSkipsTheLayer() {
        activate(repeat: TapRepeatConfig(delayMs: 10_000))
        tap()
        advance(ms: 100)
        input("Button X", 1)
        XCTAssertEqual(count(backspace, pressed: true), 2, "the tap plus the immediate repeat press")
        input("Left Shoulder", 1)
        XCTAssertEqual(sent.last?.0, shiftTab, "layer is not active while repeating")
        input("Left Shoulder", 0)
        input("Button X", 0)
        XCTAssertEqual(sent.last?.0, backspace)
        XCTAssertEqual(sent.last?.1, false, "releasing the activator releases the repeated key")
        XCTAssertEqual(count(backspace, pressed: true), count(backspace, pressed: false), "every press is released")
    }

    func testHoldingRepeatsAfterTheDelay() {
        activate(repeat: TapRepeatConfig(delayMs: 30, intervalMs: 20))
        tap()
        input("Button X", 1)
        runLoop(ms: 20)
        XCTAssertEqual(count(backspace, pressed: true), 2, "no repeats before the delay")
        runLoop(ms: 150)
        XCTAssertGreaterThanOrEqual(count(backspace, pressed: true), 5, "repeats once the delay passes")
        input("Button X", 0)
        let pressesAtRelease = count(backspace, pressed: true)
        runLoop(ms: 80)
        XCTAssertEqual(count(backspace, pressed: true), pressesAtRelease, "repeating stops on release")
        XCTAssertEqual(count(backspace, pressed: true), count(backspace, pressed: false))
    }

    func testPressAfterQuickTapWindowIsANormalHold() {
        activate(repeat: TapRepeatConfig(delayMs: 10_000))
        tap()
        advance(ms: 300)
        input("Button X", 1)
        input("Left Shoulder", 1)
        XCTAssertEqual(sent.last?.0, moveLeft, "layer is active")
        XCTAssertEqual(count(backspace, pressed: true), 1, "only the original tap")
    }

    func testRepeatIsOffWithoutTapRepeatConfig() {
        activate(repeat: nil)
        tap()
        advance(ms: 50)
        input("Button X", 1)
        input("Left Shoulder", 1)
        XCTAssertEqual(sent.last?.0, moveLeft)
        XCTAssertEqual(count(backspace, pressed: true), 1)
    }

    func testAQuickPressWithoutAPriorTapIsANormalHold() {
        activate(repeat: TapRepeatConfig(delayMs: 10_000))
        input("Button X", 1)
        input("Left Shoulder", 1)
        input("Left Shoulder", 0)
        input("Button X", 0)
        advance(ms: 50)
        input("Button X", 1)
        input("Left Shoulder", 1)
        XCTAssertEqual(sent.last?.0, moveLeft, "a hold (not a tap) never arms repeat")
        XCTAssertEqual(count(backspace, pressed: true), 0)
    }

    func testRepeatedPressReportsWhileRepeatingAreIgnored() {
        activate(repeat: TapRepeatConfig(delayMs: 10_000))
        tap()
        input("Button X", 0.7)
        input("Button X", 1)
        XCTAssertEqual(count(backspace, pressed: true), 2)
        input("Button X", 0)
        XCTAssertEqual(count(backspace, pressed: true), count(backspace, pressed: false))
    }

    func testReleaseAllStopsRepeatAndReleasesKey() {
        activate(repeat: TapRepeatConfig(delayMs: 30, intervalMs: 20))
        tap()
        input("Button X", 1)
        engine.releaseAllHeldKeys()
        let presses = count(backspace, pressed: true)
        runLoop(ms: 100)
        XCTAssertEqual(count(backspace, pressed: true), presses)
        XCTAssertEqual(count(backspace, pressed: true), count(backspace, pressed: false))
    }

    func testTapRepeatRoundTrips() throws {
        let layer = LayerConfig(name: "s", activator: .single("Button X"), bindings: [],
                                tapAction: backspace, tapRepeat: TapRepeatConfig(quickTapMs: 180, delayMs: 300, intervalMs: 40))
        XCTAssertEqual(try JSONDecoder().decode(LayerConfig.self, from: JSONEncoder().encode(layer)), layer)
        let empty = try JSONDecoder().decode(TapRepeatConfig.self, from: Data("{}".utf8))
        XCTAssertEqual(empty, TapRepeatConfig())
    }
}
