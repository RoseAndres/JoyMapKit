import XCTest
@testable import JoyMapKitCore

final class PressThresholdTests: XCTestCase {
    private var engine: MappingEngine!
    private var dispatcher: MockActionDispatcher!
    private let controller = ControllerHandle(vendorName: "Test", controllerType: .generic)
    private let click = ActionConfig.mouseClick(.init(button: .right))
    private let close = ActionConfig.keyPress(.init(keyCode: 13, modifiers: [.control, .option, .command]))

    override func setUp() {
        super.setUp()
        dispatcher = MockActionDispatcher()
        engine = MappingEngine(actionDispatcher: dispatcher)
    }

    private func input(_ element: String, _ value: Float) {
        engine.handleInput(elementName: element, value: value, from: controller)
    }

    private var presses: [Bool] { dispatcher.dispatchedActions.map(\.pressed) }

    func testDefaultThresholdIsUnchanged() {
        engine.setProfile(Profile(name: "test", bindings: [BindingConfig(input: .single("Left Trigger"), action: click)]))
        input("Left Trigger", 0.05)
        XCTAssertEqual(presses, [])
        input("Left Trigger", 0.15)
        XCTAssertEqual(presses, [true])
    }

    func testCustomThresholdControlsPressAndRelease() {
        engine.setProfile(Profile(
            name: "test",
            bindings: [BindingConfig(input: .single("Left Trigger"), action: click)],
            pressThresholds: ["Left Trigger": 0.3]
        ))
        input("Left Trigger", 0.2)
        XCTAssertEqual(presses, [], "below the threshold should not press")
        input("Left Trigger", 0.35)
        XCTAssertEqual(presses, [true])
        input("Left Trigger", 0.6)
        XCTAssertEqual(presses, [true], "staying above the threshold should not press again")
        input("Left Trigger", 0.25)
        XCTAssertEqual(presses, [true, false], "dropping to the threshold or below releases")
    }

    func testThresholdAppliesToLayerBindings() {
        engine.setProfile(Profile(
            name: "test",
            bindings: [BindingConfig(input: .single("Left Trigger"), action: click)],
            layers: [LayerConfig(name: "square", activator: .single("Button X"), bindings: [
                BindingConfig(input: .single("Left Trigger"), action: close),
            ])],
            pressThresholds: ["Left Trigger": 0.3]
        ))
        input("Button X", 1)
        input("Left Trigger", 0.2)
        XCTAssertTrue(dispatcher.dispatchedActions.isEmpty)
        input("Left Trigger", 0.5)
        XCTAssertEqual(dispatcher.dispatchedActions.count, 1)
        XCTAssertEqual(dispatcher.dispatchedActions[0].action, close)
    }

    func testThresholdOnlyAffectsListedElements() {
        engine.setProfile(Profile(
            name: "test",
            bindings: [BindingConfig(input: .single("Right Trigger"), action: click)],
            pressThresholds: ["Left Trigger": 0.3]
        ))
        input("Right Trigger", 0.15)
        XCTAssertEqual(presses, [true])
    }

    func testThresholdIsClampedSoInputCanStillPress() {
        let high = Profile(name: "high", pressThresholds: ["Left Trigger": 5])
        XCTAssertEqual(MappingEngine.pressThreshold(for: "Left Trigger", in: high), 0.99)
        let low = Profile(name: "low", pressThresholds: ["Left Trigger": -1])
        XCTAssertEqual(MappingEngine.pressThreshold(for: "Left Trigger", in: low), 0)
        let unset = Profile(name: "unset")
        XCTAssertEqual(MappingEngine.pressThreshold(for: "Left Trigger", in: unset), MappingEngine.defaultPressThreshold)
    }

    func testProfileWithoutPressThresholdsDecodes() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","name":"old","version":1,"appBundleIDs":["*"],"bindings":[],"layers":[],"sticks":{},"triggers":{}}"#
        let profile = try JSONDecoder().decode(Profile.self, from: Data(json.utf8))
        XCTAssertNil(profile.pressThresholds)
    }

    func testPressThresholdsRoundTrip() throws {
        let profile = Profile(name: "rt", pressThresholds: ["Left Trigger": 0.3, "Right Trigger": 0.45])
        let decoded = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(decoded.pressThresholds, ["Left Trigger": 0.3, "Right Trigger": 0.45])
    }
}
