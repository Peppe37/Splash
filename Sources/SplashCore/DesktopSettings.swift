import Foundation

/// Choices about how Splash sets the real macOS wallpaper. Saved in the same defaults as the power settings.
public struct DesktopSettings: Equatable, Sendable {
    /// Put the picture on every Space and display, not only the one on screen. This edits macOS's wallpaper settings file
    /// (the original is saved first and can be put back).
    public var applyToAllSpaces: Bool
    /// Put a recorded loop in System Settings → Wallpaper, so macOS plays it itself (no process of Splash, every Space, every display).
    /// Off: Splash plays the loop with its own small process, in a window under your icons.
    public var loopAsSystemWallpaper: Bool

    public init(applyToAllSpaces: Bool = true, loopAsSystemWallpaper: Bool = true) {
        self.applyToAllSpaces = applyToAllSpaces
        self.loopAsSystemWallpaper = loopAsSystemWallpaper
    }

    public static func load() -> DesktopSettings {
        let defaults = UserDefaults(suiteName: PowerSettings.defaultsSuite)
        return DesktopSettings(applyToAllSpaces: defaults?.object(forKey: "applyToAllSpaces") as? Bool ?? true,
                               loopAsSystemWallpaper: defaults?.object(forKey: "loopAsSystemWallpaper") as? Bool ?? true)
    }

    public func save() {
        let defaults = UserDefaults(suiteName: PowerSettings.defaultsSuite)
        defaults?.set(applyToAllSpaces, forKey: "applyToAllSpaces")
        defaults?.set(loopAsSystemWallpaper, forKey: "loopAsSystemWallpaper")
    }
}
