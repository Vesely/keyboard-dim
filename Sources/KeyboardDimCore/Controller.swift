/// Reads the brightness of the built-in display, from 0 to 1.
/// Returns nil when there is no reading, e.g. the lid is closed.
public protocol DisplayBrightness {
    func brightness() -> Float?
}

/// The keyboard backlight, with levels from 0 to 1.
public protocol KeyboardBacklight {
    var brightness: Float { get }
    /// Sets the level without saving it as the user's preference.
    func setTemporarily(_ level: Float)
}

public enum Event: Equatable {
    case dimmed(previous: Float)
    case restored(level: Float)
    /// The display came back, but the user had already turned the keyboard on again.
    case leftAsIs(current: Float)
}

/// Turns the keyboard backlight off while the display is at its minimum
/// and restores it once the display gets brighter.
public final class Controller {
    /// The very bottom of the brightness range, below the lowest brightness-key step.
    private let threshold: Float = 0.01
    private let display: DisplayBrightness
    private let keyboard: KeyboardBacklight
    /// A stored level means we dimmed the keyboard.
    private let store: LevelStore

    public init(display: DisplayBrightness, keyboard: KeyboardBacklight, store: LevelStore) {
        self.display = display
        self.keyboard = keyboard
        self.store = store
    }

    /// Checks the display once. Call it periodically.
    @discardableResult
    public func tick() -> Event? {
        guard let level = display.brightness() else { return nil }
        if level > threshold { return restoreIfNeeded() }
        guard store.savedLevel == nil else { return nil }

        let previous = keyboard.brightness
        store.savedLevel = previous
        keyboard.setTemporarily(0)
        return .dimmed(previous: previous)
    }

    /// Restores the keyboard if we dimmed it. Call this before exiting.
    @discardableResult
    public func restoreIfNeeded() -> Event? {
        guard let saved = store.savedLevel else { return nil }
        defer { store.savedLevel = nil }

        let current = keyboard.brightness
        guard current == 0 else { return .leftAsIs(current: current) }
        keyboard.setTemporarily(saved)
        return .restored(level: saved)
    }
}
