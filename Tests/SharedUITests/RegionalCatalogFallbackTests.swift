import Foundation
import Testing

@testable import SharedUI

/// A bundle does not fall back from `en-GB` to `en` key by key: once it has an
/// `en-GB.lproj`, a key missing from that table resolves to the key itself, so the
/// screen draws "Paywall.TrialReminder.Notification.Title" on a British phone. And a
/// key with a format specifier and no entry is compiled into the table as itself.
/// So each regional language (`en-GB`, `en-AU`, `en-CA`, `en-NZ`, `fr-CA`) a catalog
/// has is a complete copy of its parent, `en` or `fr`, with the strings that differ
/// changed.
struct RegionalCatalogFallbackTests {

    private static func table(_ localization: String, _ name: String) -> [String: Any]? {
        guard let path = Bundle.module.path(forResource: localization, ofType: "lproj") else {
            return nil
        }
        let url = URL(fileURLWithPath: path).appending(path: "Localizable.\(name)")
        return NSDictionary(contentsOf: url) as? [String: Any]
    }

    @Test(
        "every regional table holds every key of its parent, and none resolves to itself",
        arguments: ["en-GB", "en-AU", "en-CA", "en-NZ", "fr-CA"]
    )
    func regionalTableIsComplete(localization: String) throws {
        guard Bundle.module.path(forResource: localization, ofType: "lproj") != nil else { return }
        let parent = localization.hasPrefix("fr") ? "fr" : "en"
        for name in ["strings", "stringsdict"] {
            let own = Self.table(localization, name) ?? [:]
            for key in (Self.table(parent, name) ?? [:]).keys {
                #expect(own[key] != nil, "\(key) is missing from \(localization).lproj/Localizable.\(name)")
            }
            for (key, value) in own {
                #expect((value as? String) != key, "\(key) resolves to its own key in \(localization)")
            }
        }
    }
}
