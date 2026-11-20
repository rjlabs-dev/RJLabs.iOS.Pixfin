import Foundation
import Testing

@testable import Paywall

/// The paywall's String Catalog, as the built bundle holds it.
struct PaywallCatalogTests {

    /// The paywall's words are English keys, so a string nobody translated still draws, in
    /// English, inside a German or Japanese paywall. Every language's table has to hold every key
    /// English has, the regional ones included, since iOS does not fall back from them key by key.
    @Test("every paywall string is in every shipped language")
    func everyStringIsTranslated() throws {
        func table(_ localization: String) -> [String: Any]? {
            guard let path = Bundle.module.path(
                forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: localization
            ) else { return nil }
            return NSDictionary(contentsOfFile: path) as? [String: Any]
        }
        let english = try #require(table("en"))
        for localization in ["de", "es", "fr", "fr-CA", "it", "ja", "pt", "zh-Hans", "zh-Hant", "en-GB", "en-AU", "en-CA", "en-NZ"] {
            let keys = try #require(table(localization), "\(localization) has no table").keys
            let missing = Set(english.keys).subtracting(keys)
            #expect(missing.isEmpty, "\(localization) is missing \(missing.sorted())")
        }
    }
}
