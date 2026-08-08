#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Encyclopedia

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct EncyclopediaFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let store = withDependencies {
                    $0.speciesRepository = BundledSpeciesRepository()
                    $0.subscriptionService = InertSubscriptionService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { EncyclopediaFeature() }
                    )
                }
                let view = EncyclopediaScreenContent(store: store)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)
                    // The species + locked cells now use clear Liquid Glass, which
                    // can't render offscreen — swap it for the opaque fallback so the
                    // baseline captures layout/content, not the glass appearance.
                    .snapshotGlassDisabled()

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
        case freeUser
        case premiumUser

        var state: EncyclopediaFeature.State {
            var state = EncyclopediaFeature.State()
            state.sectionsByTheme = Dictionary(
                grouping: BundledSpeciesRepository().allSpecies(),
                by: \.theme
            )
            switch self {
            case .freeUser:
                state.$entitlement.withLock { $0 = .notSubscribed }
            case .premiumUser:
                state.$entitlement.withLock { $0 = .lifetime }
            }
            return state
        }

        var label: String { rawValue }
    }
}

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct EncyclopediaSpeciesDetailSnapshotTests {

    @Test(arguments: SampleSpecies.allCases, SnapshotLanguage.allCases)
    func detailSnapshot(sample: SampleSpecies, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let view = SpeciesDetailContent(species: sample.species)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(sample.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum SampleSpecies: String, CaseIterable, Sendable {
        case freshwaterGoldfish
        case tropicalReefOctopus
        case deepSeaJellyfish

        var species: Species {
            switch self {
            case .freshwaterGoldfish:
                return BundledSpeciesRepository().species(id: "goldfish")!
            case .tropicalReefOctopus:
                return BundledSpeciesRepository().species(id: "octopus")!
            case .deepSeaJellyfish:
                return BundledSpeciesRepository().species(id: "jellyfish")!
            }
        }

        var label: String { rawValue }
    }
}
#endif
