import AppDependencies
import Foundation
import Models
import Testing

@testable import SharedUI

/// Every bundled journey must resolve both of its strings from SharedUI's
/// catalog - the exact contract `Journey.displayNameKey` and
/// `Journey.descriptionKey` document.
///
/// They did not, and the failure is the same shape as the species one: the keys
/// lived in `ThemePicker`'s catalog instead, which worked for the one screen
/// that rendered them and broke the moment a second target did. A missing key
/// has **no fallback** - `Text(LocalizedStringKey(...))` draws the raw key - so
/// the gallery's species roster shipped rows reading literally
/// "Journey.FreshwaterDrift.Name".
///
/// The lesson this pins is *where*, not *whether*: the strings existed and were
/// translated into all nine languages the whole time. A key on the model rather
/// than a per-feature switch is a promise that any target can render it, and
/// that promise is only true while the catalog is the shared one.
struct JourneyDisplayNameTests {

    private let journeys = BundledJourneyRepository().allJourneys()

    /// Presence is probed with two different sentinel defaults rather than
    /// against any expected copy. `localizedString(forKey:value:table:)` hands
    /// back `value` when the key is missing, so two lookups with different
    /// sentinels agree only when a real string answered both - and the check
    /// stays honest if the copy is later reworded.
    private func resolves(_ key: String) -> Bool {
        let a = Bundle.module.localizedString(forKey: key, value: "\u{1}sentinel-a", table: nil)
        let b = Bundle.module.localizedString(forKey: key, value: "\u{1}sentinel-b", table: nil)
        return a == b
    }

    @Test("every bundled journey resolves a display name from SharedUI's catalog")
    func everyJourneyHasADisplayName() {
        #expect(journeys.count == 18)
        let missing = journeys.filter { !resolves($0.displayNameKey) }.map(\.id)
        #expect(missing.isEmpty, "journeys with no display name in SharedUI: \(missing)")
    }

    @Test("every bundled journey resolves a description from SharedUI's catalog")
    func everyJourneyHasADescription() {
        let missing = journeys.filter { !resolves($0.descriptionKey) }.map(\.id)
        #expect(missing.isEmpty, "journeys with no description in SharedUI: \(missing)")
    }

    @Test("the keys follow the documented Journey.<Name>.{Name,Description} convention")
    func keysFollowTheConvention() {
        for journey in journeys {
            #expect(journey.displayNameKey.hasPrefix("Journey."))
            #expect(journey.displayNameKey.hasSuffix(".Name"))
            #expect(journey.descriptionKey.hasPrefix("Journey."))
            #expect(journey.descriptionKey.hasSuffix(".Description"))
        }
    }
}
