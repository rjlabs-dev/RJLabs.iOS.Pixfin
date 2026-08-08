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
            for device in DeviceConfig.allCases {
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
                let view = CreatureNamingScreenContent(store: store)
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
            }
        }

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
