import CryptoKit
import Foundation
import SplashCore

/// Puts a recorded loop in System Settings → Wallpaper, as a collection called "Splash", next to Apple's own.
///
/// macOS keeps the list of its moving wallpapers (the "Aerials") in `~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json`,
/// with the videos in `aerials/videos` and a picture of each in `aerials/thumbnails`. The system also reads entries that were added to
/// that file by someone else: they show up in the Wallpaper settings, play like any other Aerial, work on every Space and display, and need
/// no process of ours to keep running. This is what other wallpaper apps do too. The format is not documented, so the entries copy the
/// shape of the ones Apple writes, and nothing but Splash's own collection is ever touched. The original file is saved first.
public enum AerialLibrary {
    /// Fixed, so Splash always finds its own collection again.
    public static let categoryID = "5917A500-0000-4000-8000-000000000001"
    public static let subcategoryID = "5917A500-0000-4000-8000-000000000002"
    public static let categoryName = "Splash"
    /// The key macOS reads the video address from. A single file is enough: the system uses what is there.
    static let videoKey = "url-4K-SDR-240FPS"

    public static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/com.apple.wallpaper/aerials")
    }
    public static var manifestURL: URL { folder.appendingPathComponent("manifest/entries.json") }
    public static func videoURL(_ assetID: String) -> URL { folder.appendingPathComponent("videos/\(assetID).mov") }
    public static func thumbnailURL(_ assetID: String) -> URL { folder.appendingPathComponent("thumbnails/\(assetID).png") }
    public static func backupURL(in paths: AppPaths) -> URL { paths.root.appendingPathComponent("aerials-entries-backup.json") }

    /// The same scene always gets the same id, so applying it again replaces its video instead of adding another one.
    public static func assetID(forScene sceneID: String) -> String {
        var bytes = Array(SHA256.hash(data: Data("splash.scene:\(sceneID)".utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x40   // version 4 layout, like the ids macOS uses
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let hex = bytes.map { String(format: "%02X", $0) }.joined()
        let parts = [hex.prefix(8), hex.dropFirst(8).prefix(4), hex.dropFirst(12).prefix(4), hex.dropFirst(16).prefix(4), hex.dropFirst(20)]
        return parts.map(String.init).joined(separator: "-")
    }

    // MARK: - The manifest (pure, so it can be tested)

    /// Adds the asset (or replaces the one with the same id) and makes sure Splash's collection exists.
    public static func adding(_ manifest: [String: Any], assetID: String, name: String, videoPath: String, thumbnailPath: String) -> [String: Any] {
        var result = manifest
        var assets = (manifest["assets"] as? [[String: Any]] ?? []).filter { $0["id"] as? String != assetID }
        let shot = "CUSTOM_" + assetID.replacingOccurrences(of: "-", with: "_")
        let ours = assets.filter { ($0["categories"] as? [String])?.contains(categoryID) == true }.count
        assets.append([
            "id": assetID,
            "localizedNameKey": name,
            "accessibilityLabel": name,
            "shotID": shot,
            "categories": [categoryID],
            "subcategories": [subcategoryID],
            "pointsOfInterest": ["0": "\(shot)_0"],
            "showInTopLevel": true,
            // Not in the shuffle: a loop is picked on purpose, never by chance.
            "includeInShuffle": false,
            "preferredOrder": ours,
            videoKey: "file://" + videoPath,
            "previewImage": "file://" + thumbnailPath,
        ])
        result["assets"] = assets

        var categories = manifest["categories"] as? [[String: Any]] ?? []
        let representative = ourAssets(in: assets).first?["id"] as? String ?? assetID
        let preview = ourAssets(in: assets).first?["previewImage"] as? String ?? "file://" + thumbnailPath
        let category: [String: Any] = [
            "id": categoryID,
            "localizedNameKey": categoryName,
            "localizedDescriptionKey": "Made with Splash",
            "representativeAssetID": representative,
            "previewImage": preview,
            "preferredOrder": 0,
            "subcategories": [[
                "id": subcategoryID,
                "localizedNameKey": categoryName,
                "localizedDescriptionKey": "Made with Splash",
                "representativeAssetID": representative,
                "previewImage": preview,
                "preferredOrder": 0,
            ] as [String: Any]],
        ]
        if let index = categories.firstIndex(where: { $0["id"] as? String == categoryID }) {
            categories[index] = category
        } else {
            categories.append(category)
        }
        result["categories"] = categories
        return result
    }

    /// Takes an asset out. When it was the last of Splash's, the collection goes too.
    public static func removing(_ manifest: [String: Any], assetID: String) -> [String: Any] {
        var result = manifest
        let assets = (manifest["assets"] as? [[String: Any]] ?? []).filter { $0["id"] as? String != assetID }
        result["assets"] = assets
        var categories = manifest["categories"] as? [[String: Any]] ?? []
        let remaining = ourAssets(in: assets)
        if let first = remaining.first {
            if let index = categories.firstIndex(where: { $0["id"] as? String == categoryID }) {
                var category = categories[index]
                category["representativeAssetID"] = first["id"]
                category["previewImage"] = first["previewImage"]
                if var subs = category["subcategories"] as? [[String: Any]], !subs.isEmpty {
                    subs[0]["representativeAssetID"] = first["id"]
                    subs[0]["previewImage"] = first["previewImage"]
                    category["subcategories"] = subs
                }
                categories[index] = category
            }
        } else {
            categories.removeAll { $0["id"] as? String == categoryID }
        }
        result["categories"] = categories
        return result
    }

    public static func contains(_ manifest: [String: Any], assetID: String) -> Bool {
        (manifest["assets"] as? [[String: Any]])?.contains { $0["id"] as? String == assetID } ?? false
    }

    static func ourAssets(in assets: [[String: Any]]) -> [[String: Any]] {
        assets.filter { ($0["categories"] as? [String])?.contains(categoryID) == true }
    }

    // MARK: - Files

    static func readManifest() -> [String: Any]? {
        guard let data = try? Data(contentsOf: manifestURL) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func writeManifest(_ manifest: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.withoutEscapingSlashes])
        try data.write(to: manifestURL, options: .atomic)
    }

    /// Saves the manifest as it was, once.
    static func backUpManifestOnce(in paths: AppPaths) {
        let backup = backupURL(in: paths)
        guard !FileManager.default.fileExists(atPath: backup.path), FileManager.default.fileExists(atPath: manifestURL.path) else { return }
        try? FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: manifestURL, to: backup)
    }

    public enum InstallError: LocalizedError {
        case notAvailable
        public var errorDescription: String? {
            "This Mac does not keep a list of moving wallpapers where Splash expected it, so the loop cannot be added to System Settings."
        }
    }

    /// Copies the video and its picture to where macOS keeps them and adds the entry. Returns the asset id.
    @discardableResult
    public static func install(video: URL, thumbnail: URL?, sceneID: String, name: String, in paths: AppPaths) throws -> String {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: manifestURL.path), readManifest() != nil else { throw InstallError.notAvailable }
        backUpManifestOnce(in: paths)
        let id = assetID(forScene: sceneID)
        try fileManager.createDirectory(at: videoURL(id).deletingLastPathComponent(), withIntermediateDirectories: true)
        try fileManager.createDirectory(at: thumbnailURL(id).deletingLastPathComponent(), withIntermediateDirectories: true)
        try replace(videoURL(id), with: video)
        if let thumbnail { try replace(thumbnailURL(id), with: thumbnail) }

        guard let manifest = readManifest() else { throw InstallError.notAvailable }
        try writeManifest(adding(manifest, assetID: id, name: name, videoPath: videoURL(id).path, thumbnailPath: thumbnailURL(id).path))
        return id
    }

    /// Takes a scene's loop out of System Settings and deletes its files.
    public static func uninstall(sceneID: String) {
        let id = assetID(forScene: sceneID)
        if let manifest = readManifest(), contains(manifest, assetID: id) {
            try? writeManifest(removing(manifest, assetID: id))
        }
        try? FileManager.default.removeItem(at: videoURL(id))
        try? FileManager.default.removeItem(at: thumbnailURL(id))
    }

    /// Whether the loop is in the list and its video is there.
    public static func isInstalled(sceneID: String) -> Bool {
        let id = assetID(forScene: sceneID)
        guard let manifest = readManifest() else { return false }
        return contains(manifest, assetID: id) && FileManager.default.fileExists(atPath: videoURL(id).path)
    }

    /// Puts the manifest back as it was before Splash first changed it.
    @discardableResult
    public static func restoreManifest(in paths: AppPaths) -> Bool {
        let backup = backupURL(in: paths)
        guard let data = try? Data(contentsOf: backup), (try? JSONSerialization.jsonObject(with: data)) is [String: Any],
              (try? data.write(to: manifestURL, options: .atomic)) != nil else { return false }
        try? FileManager.default.removeItem(at: backup)
        return true
    }

    private static func replace(_ destination: URL, with source: URL) throws {
        let fileManager = FileManager.default
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".splash-\(UUID().uuidString)")
        try fileManager.copyItem(at: source, to: staging)
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: staging)
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
    }
}
