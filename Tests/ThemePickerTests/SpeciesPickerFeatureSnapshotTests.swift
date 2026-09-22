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
struct SpeciesPickerFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    // The content view doesn't call `.onLoad`, so the repository is
                    // never read here (species are pre-populated on the state).
                    // Unimplemented catches a regression if a future `.onLoad`
                    // sneaks into the content view.
                    $0.speciesRepository = UnimplementedSpeciesRepository()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { SpeciesPickerFeature() }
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
                    SpeciesPickerScreenContent(store: store)
                    SpeciesPickerContinueBar(store: store)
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
        case freshwaterNoSelection
        case freshwaterFirstSelected
        case tropicalReefWithSelection
        case deepSeaWithSelection
        /// Satoyama is seven, and every cell still renders `symbolPlaceholder`
        /// rather than hero art - so this variant is the check that a grid of
        /// mixed silhouettes with no photography in it still lays out.
        case satoyamaWithSelection
        /// **Amazon is now the widest roster in the app at eight**, which makes
        /// this the tallest the picker has ever been asked to render. It is also
        /// the only *mixed* grid: seven placeholder cells beside the angelfish's
        /// real hero art, which the other two art-less variants cannot cover
        /// because they are uniformly one or the other.
        case amazonWithSelection
        /// Continue tapped with nothing chosen. The state every user now starts
        /// in - the roster resolving stopped checking the first creature - so
        /// the line it raises is worth a baseline of its own: it lives in the
        /// pinned bar, which is the half of this screen these suites compose
        /// back in by hand.
        case freshwaterSelectionMissing

        var state: SpeciesPickerFeature.State {
            switch self {
            case .freshwaterSelectionMissing:
                var state = SpeciesPickerFeature.State(
                    theme: .freshwater,
                    journey: Self.journey(.freshwater)
                )
                state.availableSpecies = Self.species(.freshwater)
                state.selectionMissing = true
                return state
            case .freshwaterNoSelection:
                var state = SpeciesPickerFeature.State(
                    theme: .freshwater,
                    journey: Self.journey(.freshwater)
                )
                state.availableSpecies = Self.species(.freshwater)
                return state
            case .freshwaterFirstSelected:
                var state = SpeciesPickerFeature.State(
                    theme: .freshwater,
                    journey: Self.journey(.freshwater)
                )
                let species = Self.species(.freshwater)
                state.availableSpecies = species
                state.selectedSpecies = species.first
                return state
            case .satoyamaWithSelection:
                var state = SpeciesPickerFeature.State(
                    theme: .satoyama,
                    journey: Self.journey(.satoyama)
                )
                let species = Self.species(.satoyama)
                state.availableSpecies = species
                state.selectedSpecies = species.first { $0.id == "koi" }
                return state
            case .amazonWithSelection:
                var state = SpeciesPickerFeature.State(
                    theme: .amazon,
                    journey: Self.journey(.amazon)
                )
                let species = Self.species(.amazon)
                state.availableSpecies = species
                // The angelfish deliberately: it is the one cell in this grid
                // with real art, so selecting it puts the sprite/placeholder
                // contrast on the highlighted cell where it is most visible.
                state.selectedSpecies = species.first { $0.id == "angelfish" }
                return state
            case .tropicalReefWithSelection:
                var state = SpeciesPickerFeature.State(
                    theme: .tropicalReef,
                    journey: Self.journey(.tropicalReef)
                )
                let species = Self.species(.tropicalReef)
                state.availableSpecies = species
                state.selectedSpecies = species.first
                return state
            case .deepSeaWithSelection:
                var state = SpeciesPickerFeature.State(
                    theme: .deepSea,
                    journey: Self.journey(.deepSea)
                )
                let species = Self.species(.deepSea)
                state.availableSpecies = species
                state.selectedSpecies = species.first
                return state
            }
        }

        var label: String { rawValue }

        private static func species(_ theme: SpeciesTheme) -> [Species] {
            BundledSpeciesRepository().species(in: theme)
        }

        private static func journey(_ theme: SpeciesTheme) -> Journey {
            BundledJourneyRepository().defaultJourney(for: theme)
        }
    }
}
#endif
