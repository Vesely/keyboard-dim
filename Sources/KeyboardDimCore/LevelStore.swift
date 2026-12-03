import Foundation

/// Keeps the keyboard level from before dimming, so a restarted process can still restore it.
public protocol LevelStore: AnyObject {
    var savedLevel: Float? { get set }
}

/// Stores the level in the user's defaults under `domain`.
public final class DefaultsLevelStore: LevelStore {
    private static let key = "savedKeyboardLevel"
    private let defaults: UserDefaults

    public init(domain: String) {
        defaults = UserDefaults(suiteName: domain)!
    }

    public var savedLevel: Float? {
        // Any process running as the user can write here, so only a real level counts.
        get {
            guard let level = (defaults.object(forKey: Self.key) as? NSNumber)?.floatValue, (0...1).contains(level) else { return nil }
            return level
        }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}
