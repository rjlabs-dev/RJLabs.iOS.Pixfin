import Foundation
import Testing

/// The Home Screen name comes from the app target's InfoPlist catalog, which the
/// package can't load as a bundle, so these tests read the catalog file itself.
///
/// The entry has to stay the way Xcode extracted it: English "extracted with
/// value" and still "new", so every build takes the English name from its own
/// APP_DISPLAY_NAME ("Pixfin Dev" in Debug, "Pixfin" in Release). Two edits
/// broke it in 2026-11:
/// - A translation pass marked English "translated" and added the regional
///   English copies, which pinned "Pixfin" over the build setting in Debug.
/// - Emptying the entry to undo that compiled the key itself as the name, and
///   3.2.0 and 3.3.0 showed "CFBundleDisplayName" under the icon.
struct AppDisplayNameCatalogTests {

    /// Languages that keep a fixed "Pixfin" (a brand name doesn't translate).
    /// fr-CA falls back to fr.
    private static let fixedLocalizations = [
        "de", "es", "fr", "it", "pt", "ja", "zh-Hans", "zh-Hant",
    ]

    /// Regional English copies would each pin "Pixfin" and hide "Pixfin Dev" on
    /// a Debug build in that region; without them iOS falls back to English.
    private static let regionalEnglish = ["en-AU", "en-CA", "en-GB", "en-NZ"]

    /// The repository, three levels above this file, which sits in `Tests/RootTests/`.
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static func displayNameEntry() throws -> [String: Any] {
        let url = repositoryRoot.appending(path: "App/Localization/InfoPlist.xcstrings")
        let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let strings = catalog?["strings"] as? [String: Any]
        return try #require(
            strings?["CFBundleDisplayName"] as? [String: Any],
            "No CFBundleDisplayName entry in App/Localization/InfoPlist.xcstrings."
        )
    }

    private static func stringUnit(_ localization: String, in entry: [String: Any]) -> [String: Any]? {
        let localizations = entry["localizations"] as? [String: Any]
        return (localizations?[localization] as? [String: Any])?["stringUnit"] as? [String: Any]
    }

    @Test("English takes the name from the build configuration")
    func englishFollowsTheBuildSetting() throws {
        let entry = try Self.displayNameEntry()
        #expect(
            entry["extractionState"] as? String == "extracted_with_value",
            """
            CFBundleDisplayName must stay "extracted_with_value". Manual entries \
            pin their stored value (Debug loses "Pixfin Dev") or, left empty, \
            show the raw key "CFBundleDisplayName" under the icon.
            """
        )
        let english = try #require(
            Self.stringUnit("en", in: entry),
            "English has no CFBundleDisplayName value: iOS would show the raw key."
        )
        #expect(
            english["state"] as? String == "new",
            "English must stay \"new\": marked translated, it pins \"Pixfin\" over APP_DISPLAY_NAME."
        )
        #expect((english["value"] as? String)?.isEmpty == false)
    }

    @Test("no regional English copy hides the Debug name")
    func noRegionalEnglish() throws {
        let entry = try Self.displayNameEntry()
        for localization in Self.regionalEnglish {
            #expect(
                Self.stringUnit(localization, in: entry) == nil,
                "\(localization): a CFBundleDisplayName copy pins \"Pixfin\" over APP_DISPLAY_NAME."
            )
        }
    }

    @Test("other languages show Pixfin")
    func otherLanguagesShowPixfin() throws {
        let entry = try Self.displayNameEntry()
        for localization in Self.fixedLocalizations {
            let value = Self.stringUnit(localization, in: entry)?["value"] as? String
            #expect(
                value == "Pixfin",
                "\(localization): CFBundleDisplayName is \(value.map { "\"\($0)\"" } ?? "missing")."
            )
        }
    }
}
