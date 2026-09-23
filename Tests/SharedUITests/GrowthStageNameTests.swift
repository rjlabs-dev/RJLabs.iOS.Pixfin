import AppDependencies
import Foundation
import Models
import Testing

@testable import SharedUI

/// Every growth stage in the bundled catalog must name itself in all nine
/// localizations.
///
/// A stage name renders through `Text(LocalizedStringKey(stage.nameKey))` on
/// the tank's day line, the widget, the watch, the share cards and the
/// encyclopedia, and a missing key has no fallback: it draws itself, so the
/// day line reads "Day 3 · GrowthStage.InsectLarva". Probing only the default
/// bundle would ask English alone, and a key present in English but missing
/// from one catalog fails exactly the same way on a phone set to that
/// language.
///
/// Iterates the catalog rather than naming stages, so a stage key a new species
/// adds, or one an existing stage is moved onto, is covered the moment it
/// exists.
struct GrowthStageNameTests {

    /// The nine shipped localizations, mirroring `MorphDisplayNameTests`.
    private static let localizations = [
        "en", "de", "es", "fr", "it", "ja", "pt", "zh-Hans", "zh-Hant",
    ]

    /// Not a plausible string: `localizedString(forKey:value:table:)` hands it
    /// straight back when the key is absent, which is the only signal it gives.
    private static let sentinel = "\u{1}pixfin.missing"

    private static func localizedBundle(_ localization: String) throws -> Bundle {
        let path = try #require(
            Bundle.module.path(forResource: localization, ofType: "lproj"),
            "\(localization).lproj is not in the SharedUI bundle: the localization did not ship"
        )
        return try #require(Bundle(path: path))
    }

    /// Key-echo and empty both count as absent: each renders as the raw key or
    /// as nothing, which is the defect either way.
    private static func resolves(_ key: String, in bundle: Bundle) -> Bool {
        let value = bundle.localizedString(forKey: key, value: sentinel, table: nil)
        return value != sentinel && value != key && !value.isEmpty
    }

    @Test("every bundled growth stage has a name in all nine localizations")
    func everyStageIsNamedEverywhere() throws {
        let keys = Set(BundledSpeciesRepository().allSpecies().flatMap { $0.growthStages.map(\.nameKey) })
        #expect(!keys.isEmpty)

        for localization in Self.localizations {
            let bundle = try Self.localizedBundle(localization)
            for key in keys.sorted() {
                #expect(Self.resolves(key, in: bundle), "\(key) is missing from \(localization)")
            }
        }
    }

    /// The probe has to be able to fail, or the test above would keep passing
    /// after a refactor broke the lookup.
    @Test("the probe reports a genuinely absent stage key as missing")
    func probeDetectsAMissingKey() throws {
        let bundle = try Self.localizedBundle("ja")
        #expect(!Self.resolves("GrowthStage.NotARealStage", in: bundle))
        #expect(Self.resolves("GrowthStage.InsectLarva", in: bundle))
    }
}
