#if os(iOS)
import AppDependencies
import Models
import Testing
import UIKit

@testable import ThemePicker

/// The journey card shows an SF Symbol hinting at the scene's particle layer.
///
/// **A name that is not a real symbol fails silently.** `UIImage(systemName:)`
/// returns nil, SwiftUI draws nothing, and the card ships with a blank square —
/// no crash, no warning, and nothing in a diff to notice, because a symbol name
/// is just a string. `sunset-reef` shipped exactly that with a guessed
/// `chain.fill`, which is not in the symbol set.
///
/// This is the cheapest possible guard against it: resolve every name the mapping
/// can return, including the no-particle fallback.
@MainActor
struct JourneyPickerSymbolTests {

    @Test("every particle kind maps to a symbol that actually renders",
          arguments: ParticleKind.allCases)
    func everyKindResolves(kind: ParticleKind) {
        let name = JourneyParticleSymbol.name(for: kind)
        #expect(
            UIImage(systemName: name) != nil,
            "\(kind) → \"\(name)\" is not an SF Symbol, so the card renders blank"
        )
    }

    /// The fallback a journey with no particle layer falls back to. It has never
    /// been exercised by a shipped journey — every one declares a kind — which is
    /// precisely why it is worth resolving here rather than trusting.
    @Test("the no-particle fallback resolves too")
    func fallbackResolves() {
        let name = JourneyParticleSymbol.name(for: nil)
        #expect(UIImage(systemName: name) != nil, "\"\(name)\" is not an SF Symbol")
    }

    /// Two journeys in the same picker showing the same icon makes the hint
    /// useless, and the mapping's own doc claims they are kept distinct. Checked
    /// per theme, because that is the only grouping a user ever sees at once.
    @Test("no two journeys in one theme share an icon", arguments: SpeciesTheme.allCases)
    func symbolsAreDistinctWithinATheme(theme: SpeciesTheme) {
        let journeys = BundledJourneyRepository().journeys(in: theme)
        let names = journeys.map { JourneyParticleSymbol.name(for: $0.keyframes.last?.particleConfig?.kind) }
        #expect(
            Set(names).count == names.count,
            "\(theme) repeats an icon across \(journeys.map(\.id)): \(names)"
        )
    }
}
#endif
