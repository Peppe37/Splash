import Foundation
import Testing
@testable import SplashPlatform

/// A manifest shaped like the one macOS keeps, with an Apple category and asset, and someone else's custom collection
/// (which must never be touched).
@Suite("AerialLibrary")
struct AerialLibraryTests {
    static let video = "/Users/test/Library/Application Support/com.apple.wallpaper/aerials/videos/X.mov"
    static let thumb = "/Users/test/Library/Application Support/com.apple.wallpaper/aerials/thumbnails/X.png"

    static func manifest() -> [String: Any] {
        let apple: [String: Any] = ["id": "APPLE-ASSET", "localizedNameKey": "Sierra", "categories": ["APPLE-CAT"], "showInTopLevel": true]
        let other: [String: Any] = ["id": "OTHER-ASSET", "localizedNameKey": "Frogs", "categories": ["OTHER-CAT"], "shotID": "CUSTOM_OTHER"]
        return [
            "version": 1, "localizationVersion": "22L-1", "initialAssetCount": 4,
            "assets": [apple, other],
            "categories": [["id": "APPLE-CAT", "localizedNameKey": "Landscapes"], ["id": "OTHER-CAT", "localizedNameKey": "Other"]],
        ]
    }

    static func add(_ id: String = "ID-1", name: String = "Aurora", to manifest: [String: Any] = manifest()) -> [String: Any] {
        AerialLibrary.adding(manifest, assetID: id, name: name, videoPath: video, thumbnailPath: thumb)
    }

    @Test func theSameSceneAlwaysGetsTheSameId() {
        let first = AerialLibrary.assetID(forScene: "aurora")
        #expect(first == AerialLibrary.assetID(forScene: "aurora"))
        #expect(first != AerialLibrary.assetID(forScene: "waves"))
        // Looks like the ids macOS uses: 8-4-4-4-12 hex digits, upper case, version 4 layout.
        #expect(first.range(of: #"^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$"#, options: .regularExpression) != nil)
    }

    @Test func addsTheAssetAndTheCollection() throws {
        let result = Self.add()
        let assets = try #require(result["assets"] as? [[String: Any]])
        #expect(assets.count == 3)
        let asset = try #require(assets.first { $0["id"] as? String == "ID-1" })
        #expect(asset["localizedNameKey"] as? String == "Aurora")
        #expect(asset["categories"] as? [String] == [AerialLibrary.categoryID])
        #expect(asset["url-4K-SDR-240FPS"] as? String == "file://" + Self.video)
        #expect(asset["previewImage"] as? String == "file://" + Self.thumb)
        #expect(asset["shotID"] as? String == "CUSTOM_ID_1")
        #expect(asset["includeInShuffle"] as? Bool == false)

        let categories = try #require(result["categories"] as? [[String: Any]])
        let ours = try #require(categories.first { $0["id"] as? String == AerialLibrary.categoryID })
        #expect(ours["localizedNameKey"] as? String == "Splash")
        #expect(ours["representativeAssetID"] as? String == "ID-1")
        #expect((ours["subcategories"] as? [[String: Any]])?.first?["id"] as? String == AerialLibrary.subcategoryID)
        #expect(AerialLibrary.contains(result, assetID: "ID-1"))
    }

    @Test func addingTheSameSceneAgainReplacesItAndAddsNothing() throws {
        var result = Self.add(name: "Aurora")
        result = Self.add(name: "Aurora (renamed)", to: result)
        let assets = try #require(result["assets"] as? [[String: Any]])
        #expect(assets.filter { $0["id"] as? String == "ID-1" }.count == 1)
        #expect(assets.first { $0["id"] as? String == "ID-1" }?["localizedNameKey"] as? String == "Aurora (renamed)")
        #expect((result["categories"] as? [[String: Any]])?.filter { $0["id"] as? String == AerialLibrary.categoryID }.count == 1)
    }

    @Test func severalScenesShareTheOneCollection() throws {
        var result = Self.add("ID-1")
        result = Self.add("ID-2", name: "Waves", to: result)
        let categories = try #require(result["categories"] as? [[String: Any]])
        #expect(categories.filter { $0["id"] as? String == AerialLibrary.categoryID }.count == 1)
        let ours = (result["assets"] as? [[String: Any]] ?? []).filter { ($0["categories"] as? [String])?.contains(AerialLibrary.categoryID) == true }
        #expect(ours.count == 2)
        #expect(Set(ours.compactMap { $0["preferredOrder"] as? Int }) == [0, 1])
    }

    @Test func nothingOfAppleOrOfOtherAppsIsTouched() throws {
        let before = Self.manifest()
        let result = Self.add()
        #expect((result["version"] as? Int) == 1)
        #expect(result["initialAssetCount"] as? Int == 4)
        let assets = try #require(result["assets"] as? [[String: Any]])
        #expect(assets.contains { $0["id"] as? String == "APPLE-ASSET" })
        #expect(assets.contains { $0["id"] as? String == "OTHER-ASSET" })
        let categories = try #require(result["categories"] as? [[String: Any]])
        #expect(categories.contains { $0["id"] as? String == "APPLE-CAT" })
        #expect(categories.contains { $0["id"] as? String == "OTHER-CAT" })
        #expect((before["assets"] as? [[String: Any]])?.count == 2)
    }

    @Test func removingTheLastOneRemovesTheCollectionToo() throws {
        var result = Self.add("ID-1")
        result = Self.add("ID-2", name: "Waves", to: result)

        result = AerialLibrary.removing(result, assetID: "ID-1")
        var categories = try #require(result["categories"] as? [[String: Any]])
        let ours = try #require(categories.first { $0["id"] as? String == AerialLibrary.categoryID })
        #expect(ours["representativeAssetID"] as? String == "ID-2")

        result = AerialLibrary.removing(result, assetID: "ID-2")
        categories = try #require(result["categories"] as? [[String: Any]])
        #expect(!categories.contains { $0["id"] as? String == AerialLibrary.categoryID })
        // Back to what it was: the other collections are all that is left.
        #expect((result["assets"] as? [[String: Any]])?.count == 2)
        #expect(categories.count == 2)
    }

    @Test func theResultIsValidJSON() throws {
        let data = try JSONSerialization.data(withJSONObject: Self.add(), options: [.withoutEscapingSlashes])
        let back = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(AerialLibrary.contains(back, assetID: "ID-1"))
    }
}

@Suite("Choosing a moving wallpaper")
struct ChoosingAerialTests {
    static let id = "ABCDEF00-0000-4000-8000-000000000001"

    @Test func everySpaceGetsTheMovingWallpaper() throws {
        let result = try #require(WallpaperStore.choosing(aerial: Self.id, in: WallpaperStoreTests.store()))
        let state = WallpaperStore.spacesShowing(aerial: Self.id, in: result.root)
        #expect(result.spaces == 3)
        #expect(state.showing == 3 && state.total == 3)
    }

    @Test func everyDisplayAndTheDisplayDefaultsGetItToo() throws {
        let result = try #require(WallpaperStore.choosing(aerial: Self.id, in: WallpaperStoreTests.store()))
        let spaces = try #require(result.root["Spaces"] as? [String: Any])
        for (_, value) in spaces {
            for (_, entry) in try #require((value as? [String: Any])?["Displays"] as? [String: Any]) {
                #expect(WallpaperStore.aerialID(of: try #require(entry as? [String: Any])) == Self.id)
            }
        }
        for (_, entry) in try #require(result.root["Displays"] as? [String: Any]) {
            #expect(WallpaperStore.aerialID(of: try #require(entry as? [String: Any])) == Self.id)
        }
    }

    @Test func theScreenSaverIsLeftAsItWas() throws {
        // A Space whose desktop and screen saver were one linked choice keeps that choice as its screen saver.
        let result = try #require(WallpaperStore.choosing(aerial: Self.id, in: WallpaperStoreTests.store()))
        let spaces = try #require(result.root["Spaces"] as? [String: Any])
        let second = try #require((spaces["SPACE-2"] as? [String: Any])?["Default"] as? [String: Any])
        #expect(second["Type"] as? String == "individual")
        let idle = try #require(second["Idle"] as? [String: Any])
        let choice = try #require(((idle["Content"] as? [String: Any])?["Choices"] as? [[String: Any]])?.first)
        #expect(choice["Provider"] as? String == "com.apple.wallpaper.choice.aerials")
        #expect(choice["Configuration"] as? Data == Data([3]))   // the old choice, untouched
        // And a Space that already had separate choices keeps its screen saver too.
        let first = try #require((spaces["SPACE-1"] as? [String: Any])?["Default"] as? [String: Any])
        #expect(((first["Idle"] as? [String: Any])?["Content"] as? [String: Any]) != nil)
    }

    @Test func theChoiceIsJustTheAssetId() throws {
        let result = try #require(WallpaperStore.choosing(aerial: Self.id, in: WallpaperStoreTests.store()))
        let spaces = try #require(result.root["Spaces"] as? [String: Any])
        let entry = try #require((spaces["SPACE-3"] as? [String: Any])?["Default"] as? [String: Any])
        let desktop = try #require(entry["Desktop"] as? [String: Any])
        let content = try #require(desktop["Content"] as? [String: Any])
        let choices = try #require(content["Choices"] as? [[String: Any]])
        let data = try #require(choices[0]["Configuration"] as? Data)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        let configuration = try #require(plist as? [String: Any])
        #expect(configuration["assetID"] as? String == Self.id)
        #expect(configuration.count == 1)
    }

    @Test func nothingChangesWithoutAnAerialToCopyTheShapeFrom() {
        var store = WallpaperStoreTests.store()
        store["SystemDefault"] = ["Type": "linked", "Linked": ["Content": ["Choices": [["Provider": "com.apple.wallpaper.choice.image"]]]]]
        store["Displays"] = [String: Any]()
        // A picture everywhere, and no Aerial even in the screen saver.
        var picture = WallpaperStoreTests.pictureEntry("/x.png", date: Date())
        picture["Idle"] = nil
        store["Spaces"] = ["SPACE-1": ["Default": picture, "Displays": [String: Any]()]]
        #expect(WallpaperStore.choosing(aerial: Self.id, in: store) == nil)
        #expect(WallpaperStore.choosing(aerial: Self.id, in: [:]) == nil)
    }

    @Test func theScreenSaversAerialIsAGoodModelWhenNoDesktopHasOne() throws {
        // Every desktop shows a picture, as after Splash set one: only the screen savers are still Aerials.
        var store = WallpaperStoreTests.store()
        let picture = WallpaperStoreTests.pictureEntry(WallpaperStoreTests.picture, date: Date())
        store["SystemDefault"] = picture
        store["Displays"] = ["DISPLAY-A": picture]
        store["Spaces"] = ["SPACE-1": ["Default": picture, "Displays": ["DISPLAY-A": picture]], "SPACE-2": ["Default": picture, "Displays": ["DISPLAY-A": picture]]]
        let result = try #require(WallpaperStore.choosing(aerial: Self.id, in: store))
        let state = WallpaperStore.spacesShowing(aerial: Self.id, in: result.root)
        #expect(state.showing == 2 && state.total == 2)
    }

    @Test func otherKeysOfTheFileAreLeftAlone() throws {
        let result = try #require(WallpaperStore.choosing(aerial: Self.id, in: WallpaperStoreTests.store()))
        #expect(result.root["AllSpacesAndDisplays"] as? String == "$null")
        #expect((result.root["SystemDefault"] as? [String: Any])?["Type"] as? String == "linked")
        #expect(Set(result.root.keys) == Set(WallpaperStoreTests.store().keys))
    }
}
