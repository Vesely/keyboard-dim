import CoreGraphics
import Foundation

// Both classes load private Apple frameworks at runtime, because macOS has no public API
// for the built-in display brightness or the keyboard backlight. Every symbol is checked
// first, so an unsupported macOS gets a clear error instead of a crash.

public struct UnsupportedError: Error, CustomStringConvertible {
    public let description: String
}

/// Built-in display brightness via DisplayServices.framework.
public final class BuiltInDisplay: DisplayBrightness {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private let getBrightness: GetBrightness

    public init() throws {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
              let symbol = dlsym(handle, "DisplayServicesGetBrightness")
        else { throw UnsupportedError(description: "DisplayServices is not available on this macOS version.") }
        getBrightness = unsafeBitCast(symbol, to: GetBrightness.self)
    }

    public func brightness() -> Float? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success,
              let builtIn = ids.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 })
        else { return nil }

        var level: Float = 0
        return getBrightness(builtIn, &level) == 0 ? level : nil
    }
}

/// Built-in keyboard backlight via CoreBrightness.framework (KeyboardBrightnessClient).
public final class BuiltInKeyboard: KeyboardBacklight {
    private typealias GetFloat = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias GetBool = @convention(c) (AnyObject, Selector, UInt64) -> Bool
    private typealias SetLevel = @convention(c) (AnyObject, Selector, Float, Int32, Bool, UInt64) -> Bool

    private static let getSelector = NSSelectorFromString("brightnessForKeyboard:")
    private static let setSelector = NSSelectorFromString("setBrightness:fadeSpeed:commit:forKeyboard:")
    private static let builtInSelector = NSSelectorFromString("isKeyboardBuiltIn:")
    private static let idsSelector = NSSelectorFromString("copyKeyboardBacklightIDs")

    /// Close to the fade of the brightness keys.
    private static let fadeMilliseconds: Int32 = 300

    private let client: NSObject
    private let getLevel: GetFloat
    private let setLevel: SetLevel
    private let keyboardID: UInt64

    public init() throws {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW) != nil,
              let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type
        else { throw UnsupportedError(description: "CoreBrightness keyboard control is not available on this macOS version.") }

        let client = type.init()
        let required = [Self.getSelector, Self.setSelector, Self.builtInSelector, Self.idsSelector]
        guard required.allSatisfy(client.responds(to:)) else {
            throw UnsupportedError(description: "This macOS version changed the keyboard backlight API.")
        }

        let isBuiltIn = unsafeBitCast(client.method(for: Self.builtInSelector), to: GetBool.self)
        let ids = (client.perform(Self.idsSelector)?.takeRetainedValue() as? [NSNumber])?.map(\.uint64Value) ?? []
        guard let id = ids.first(where: { isBuiltIn(client, Self.builtInSelector, $0) }) else {
            throw UnsupportedError(description: "No built-in keyboard backlight found.")
        }

        self.client = client
        keyboardID = id
        getLevel = unsafeBitCast(client.method(for: Self.getSelector), to: GetFloat.self)
        setLevel = unsafeBitCast(client.method(for: Self.setSelector), to: SetLevel.self)
    }

    public var brightness: Float {
        getLevel(client, Self.getSelector, keyboardID)
    }

    public func setTemporarily(_ level: Float) {
        // commit: false changes the backlight without saving it as the user's level,
        // so auto-brightness and the saved setting survive even if this process dies.
        _ = setLevel(client, Self.setSelector, level, Self.fadeMilliseconds, false, keyboardID)
    }
}
