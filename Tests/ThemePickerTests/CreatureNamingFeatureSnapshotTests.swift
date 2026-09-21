#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import Sharing
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import ThemePicker

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct CreatureNamingFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    // No analytics fires from the content view (the `.onLoad`
                    // hook lives on the outer `CreatureNamingView`), but override
                    // defensively so a future `.task`/`.onLoad` can't mutate
                    // state mid-render.
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { CreatureNamingFeature() }
                    )
                }
                // On the real screen the CTA sits below the scroll view rather
                // than inside it, so it is composed back in here rather than
                // dropped - otherwise these baselines would stop covering the
                // step's primary action entirely. `spacing: 0` because both
                // halves carry their own padding. The bar took a
                // `reduceMotion` for the CTA's attention pulse; the pulse is gone
                // from the flow's steps, so there is nothing left to freeze.
                let view = VStack(spacing: 0) {
                    CreatureNamingScreenContent(store: store)
                    CreatureNamingConfirmBar(store: store)
                }
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        /// A real species (goldfish) whose `-hero` imageset ships — renders
        /// the hero art in the header circle.
        case heroShipped
        /// A synthetic species whose id resolves to no `-hero` imageset —
        /// renders the `symbolPlaceholder` SF Symbol fallback. Locks that
        /// branch now that all 14 real species ship heroes.
        case heroMissingFallback
        /// The colour-morph row, priced. It renders only once the offers are
        /// resolved and a price has come back, and this suite renders the
        /// content view directly - which dispatches no `.onLoad` - so the row
        /// was absent from every baseline until this variant seeded both by
        /// hand. Its trailing text is where the locale risk sits: a price on one
        /// side of the row and a species name on the other, in nine languages.
        case morphRowPriced
        /// The same row for someone holding an unspent credit, for whom the
        /// morph is already free: no price at all, only the chevron. The name
        /// is kept from when the row read "Included", so its baselines stay the
        /// same files.
        case morphRowIncluded

        var state: CreatureNamingFeature.State {
            switch self {
            case .heroShipped:
                return CreatureNamingFeature.State(
                    theme: .freshwater,
                    journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
                    species: BundledSpeciesRepository().species(in: .freshwater)[0]
                )
            case .heroMissingFallback:
                return CreatureNamingFeature.State(
                    theme: .freshwater,
                    journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
                    species: Self.noHeroSpecies
                )
            case .morphRowPriced:
                var state = Self.goldfishState()
                state.offers = Self.goldfishMorphs
                state.morphPrice = "$0.99"
                return state
            case .morphRowIncluded:
                // No price needed: `showsMorphRow` accepts either a price or a
                // morph that is already free, and a credit is the second.
                var state = Self.goldfishState(
                    credit: PendingMorph(variantID: nil, transactionID: 1)
                )
                state.offers = Self.goldfishMorphs
                return state
            }
        }

        private static func goldfishState(credit: PendingMorph? = nil) -> CreatureNamingFeature.State {
            CreatureNamingFeature.State(
                theme: .freshwater,
                journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
                species: BundledSpeciesRepository().species(in: .freshwater)[0],
                pendingMorph: Shared(value: credit)
            )
        }

        /// Both shipped goldfish morphs. The row previews the first.
        private static let goldfishMorphs = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]

        var label: String { rawValue }

        /// Id is deliberately not one of the 14 shipped species, so
        /// `Species.image(.hero)` returns nil and the view falls back to the
        /// `symbolPlaceholder`.
        private static let noHeroSpecies = Species(
            id: "snapshot-no-hero",
            theme: .freshwater,
            scientificName: "Exemplum nullum",
            conservationStatus: .leastConcern,
            growthStages: [GrowthStage(id: "mature", nameKey: "GrowthStage.mature.Name")],
            symbolPlaceholder: "fish"
        )
    }
}
#endif
