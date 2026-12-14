import Foundation
import SplashCore

/// A recorded loop as a real macOS wallpaper: it is added to System Settings → Wallpaper under "Splash" and chosen on every Space and
/// display. macOS plays it itself, like one of its own Aerials, so nothing of Splash has to keep running.
public enum SystemLoop {
    /// Installs the loop and makes it the wallpaper everywhere. Throws if this Mac does not keep its list of moving wallpapers where
    /// Splash expects, so the caller can fall back to playing the loop with the runner.
    @MainActor
    public static func apply(video: URL, thumbnail: URL?, sceneID: String, name: String, in paths: AppPaths) async throws -> WallpaperStore.Outcome {
        // The settings file is saved before the first change, so the user's own wallpapers can be put back.
        WallpaperStore.backUpOnce(in: paths)
        let assetID = try AerialLibrary.install(video: video, thumbnail: thumbnail, sceneID: sceneID, name: name, in: paths)
        return await WallpaperStore.chooseAerial(assetID, in: paths)
    }

    /// Takes a scene's loop out of System Settings. If it is the wallpaper right now, put the previous one back first.
    public static func remove(sceneID: String) {
        AerialLibrary.uninstall(sceneID: sceneID)
    }
}
