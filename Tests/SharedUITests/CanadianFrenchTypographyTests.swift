import Foundation
import Testing

@testable import SharedUI

/// The `fr` catalog follows French typography, a space before ? ! and ;, and
/// `fr-CA` overrides every string that has one, since Quebec typography (and
/// iOS's own fr-CA strings) put no space there. A colon keeps its space in both.
struct CanadianFrenchTypographyTests {

    private static func strings(_ localization: String) throws -> [String: String] {
        let path = try #require(
            Bundle.module.path(forResource: localization, ofType: "lproj"),
            "\(localization).lproj is not in the SharedUI bundle"
        )
        let url = URL(fileURLWithPath: path).appending(path: "Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    /// A space, a no-break space or a narrow no-break space right before ? ! or ;.
    private static func hasSpaceBeforeHighPunctuation(_ value: String) -> Bool {
        value.range(of: "\\S[ \\u00A0\\u202F]+[?!;]", options: .regularExpression) != nil
    }

    @Test("fr-CA puts no space before ? ! or ;")
    func canadianCatalogHasNoSpaceBeforeHighPunctuation() throws {
        for (key, value) in try Self.strings("fr-CA") {
            #expect(!Self.hasSpaceBeforeHighPunctuation(value), "\(key) keeps a space before ? ! or ; in fr-CA")
        }
    }

    @Test("fr-CA overrides every fr string with a space before ? ! or ;")
    func canadianCatalogOverridesFrenchSpacing() throws {
        let canadian = try Self.strings("fr-CA")
        for (key, value) in try Self.strings("fr") where Self.hasSpaceBeforeHighPunctuation(value) {
            #expect(canadian[key] != nil, "\(key) has no fr-CA override")
        }
    }
}
