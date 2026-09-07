import Foundation
import Models
import Testing

@testable import MorphOffer

/// The way back's own three bullets must exist in MorphOffer's catalog, one per
/// `CreatureVariant.factCount`.
///
/// Same hazard `MorphDisplayNameTests` guards on the morph side, one degree
/// worse: these keys are **assembled from an index** rather than written as
/// literals, so nothing in the file names them and a mismatch between the loop
/// bound and the catalog is invisible until the sheet draws
/// "MorphOffer.Canonical.Fact4" where a sentence belongs. There is no fallback -
/// a `Text(LocalizedStringKey(...))` for a key nothing has renders the key.
///
/// It counts up to `CreatureVariant.factCount` rather than to a literal three,
/// which is what makes it a guard rather than a restatement: raising that
/// constant fails here instead of shipping a blank-looking bullet.
struct MorphOfferCanonicalCopyTests {

    /// Two different sentinel defaults rather than a comparison against the key
    /// itself: `localizedString(forKey:value:table:)` hands back `value` when
    /// the key is missing, so two lookups agree only when a real string
    /// answered both.
    private func hasLocalizedString(forKey key: String) -> Bool {
        let a = Bundle.module.localizedString(forKey: key, value: "\u{1}sentinel-a", table: nil)
        let b = Bundle.module.localizedString(forKey: key, value: "\u{1}sentinel-b", table: nil)
        return a == b
    }

    @Test("the canonical entry resolves a fact for every slot a morph fills")
    func canonicalFactsResolve() {
        for index in 1...CreatureVariant.factCount {
            let key = "MorphOffer.Canonical.Fact\(index)"
            #expect(
                hasLocalizedString(forKey: key),
                """
                No "\(key)" in MorphOffer/Resources/Localizable.xcstrings. The \
                way back draws three bullets like every other entry on the \
                strip, so a missing one renders the raw key.
                """
            )
        }
    }

    @Test("the canonical blurb resolves")
    func canonicalBlurbResolves() {
        #expect(hasLocalizedString(forKey: "MorphOffer.Canonical.Blurb"))
    }
}
