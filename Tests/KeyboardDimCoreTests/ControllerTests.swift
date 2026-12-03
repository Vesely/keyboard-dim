import KeyboardDimCore
import XCTest

private final class FakeDisplay: DisplayBrightness {
    var level: Float? = 0.6
    func brightness() -> Float? { level }
}

private final class FakeStore: LevelStore {
    var savedLevel: Float?
}

private final class FakeKeyboard: KeyboardBacklight {
    var brightness: Float = 0.4
    var store: LevelStore?
    var storedLevelAtLastSet: Float?
    func setTemporarily(_ level: Float) {
        storedLevelAtLastSet = store?.savedLevel
        brightness = level
    }
}

final class ControllerTests: XCTestCase {
    private var display: FakeDisplay!
    private var keyboard: FakeKeyboard!
    private var store: FakeStore!
    private var controller: Controller!

    override func setUp() {
        display = FakeDisplay()
        keyboard = FakeKeyboard()
        store = FakeStore()
        keyboard.store = store
        controller = Controller(display: display, keyboard: keyboard, store: store)
    }

    func testDoesNothingWhileDisplayIsBright() {
        XCTAssertNil(controller.tick())
        XCTAssertEqual(keyboard.brightness, 0.4)
    }

    func testDimsKeyboardWhenDisplayReachesMinimum() {
        display.level = 0
        XCTAssertEqual(controller.tick(), .dimmed(previous: 0.4))
        XCTAssertEqual(keyboard.brightness, 0)
    }

    func testSavesLevelBeforeTurningKeyboardOff() {
        display.level = 0
        controller.tick()
        XCTAssertEqual(keyboard.storedLevelAtLastSet, 0.4)
    }

    func testKeepsOriginalLevelAcrossRepeatedTicks() {
        display.level = 0
        controller.tick()
        XCTAssertNil(controller.tick())
        XCTAssertEqual(store.savedLevel, 0.4)
    }

    func testRestoresKeyboardWhenDisplayGetsBrighter() {
        display.level = 0
        controller.tick()
        display.level = 0.2
        XCTAssertEqual(controller.tick(), .restored(level: 0.4))
        XCTAssertEqual(keyboard.brightness, 0.4)
        XCTAssertNil(store.savedLevel)
    }

    func testLeavesKeyboardAloneIfUserTurnedItOnMeanwhile() {
        display.level = 0
        controller.tick()
        keyboard.brightness = 0.8
        display.level = 0.5
        XCTAssertEqual(controller.tick(), .leftAsIs(current: 0.8))
        XCTAssertEqual(keyboard.brightness, 0.8)
    }

    func testIgnoresMissingDisplayReading() {
        display.level = nil
        XCTAssertNil(controller.tick())
        XCTAssertEqual(keyboard.brightness, 0.4)
    }

    func testRestoreIfNeededBeforeExit() {
        display.level = 0
        controller.tick()
        XCTAssertEqual(controller.restoreIfNeeded(), .restored(level: 0.4))
        XCTAssertNil(controller.restoreIfNeeded())
    }

    func testRestartedWhileDimmedStillRestoresSavedLevel() {
        keyboard.brightness = 0
        store.savedLevel = 0.4
        XCTAssertEqual(controller.tick(), .restored(level: 0.4))
        XCTAssertEqual(keyboard.brightness, 0.4)
    }

    func testRestartedWhileDimmedKeepsSavedLevelAtMinimum() {
        keyboard.brightness = 0
        display.level = 0
        store.savedLevel = 0.4
        XCTAssertNil(controller.tick())
        XCTAssertEqual(store.savedLevel, 0.4)
    }

    func testDefaultsStoreIgnoresInvalidLevel() {
        let domain = "keyboard-dim.tests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: domain) }
        let store = DefaultsLevelStore(domain: domain)
        store.savedLevel = 0.4
        XCTAssertEqual(store.savedLevel, 0.4)
        for invalid in [Float.nan, -1, 2] {
            UserDefaults(suiteName: domain)!.set(invalid, forKey: "savedKeyboardLevel")
            XCTAssertNil(store.savedLevel)
        }
    }
}
