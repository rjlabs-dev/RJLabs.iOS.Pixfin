#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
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
        /// the hero art in the header circle, over the empty field with the
        /// goldfish's suggested name greyed out in it, as the step opens.
        case heroShipped
        /// A synthetic species whose id resolves to no `-hero` imageset —
        /// renders the `symbolPlaceholder` SF Symbol fallback. Locks that
        /// branch now that all 14 real species ship heroes. It has no
        /// suggested name either, so its field shows the descriptive
        /// placeholder instead: the other fallback this variant locks.
        case heroMissingFallback
        /// The colour-morph row - sprite, caption, the name or the count of
        /// choices, and the chevron. It renders once the offers are resolved,
        /// and this suite renders the content view directly (which dispatches no
        /// `.onLoad`), so the row was absent from every baseline until this
        /// variant seeded them by hand.
        ///
        /// There were two of these: this one, and a `morphRowPriced` carrying a
        /// `$0.99` on the trailing edge, which is where the locale risk sat -
        /// a price on one side of the row and a species name on the other. Every
        /// morph is free, so the price is gone and the two renderings are one.
        /// The name is kept from when the row read "Included", so this variant's
        /// baselines stay the same files.
        case morphRowIncluded
        /// Start tank tapped with no name typed. The field opens empty, so this
        /// is one tap from where every user starts, and the line it raises lives
        /// in the pinned bar - the half of the screen this suite composes back
        /// in by hand - so it gets a baseline of its own, as the pickers' do.
        case nameMissing

        var state: CreatureNamingFeature.State {
            switch self {
            case .nameMissing:
                var state = Self.goldfishState()
                state.nameMissing = true
                state.nameRequests = 1
                return state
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
            case .morphRowIncluded:
                var state = Self.goldfishState()
                state.availableMorphs = Self.goldfishMorphs
                return state
            }
        }

        private static func goldfishState() -> CreatureNamingFeature.State {
            CreatureNamingFeature.State(
                theme: .freshwater,
                journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
                species: BundledSpeciesRepository().species(in: .freshwater)[0]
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
