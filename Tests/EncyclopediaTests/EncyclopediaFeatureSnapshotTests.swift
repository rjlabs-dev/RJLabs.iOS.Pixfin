#if os(iOS)
import AppDependencies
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

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.speciesRepository = BundledSpeciesRepository.shared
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
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(variant.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case freeUser
        case premiumUser

        var state: EncyclopediaFeature.State {
            var state = EncyclopediaFeature.State()
            state.sectionsByTheme = Dictionary(
                grouping: BundledSpeciesRepository.shared.allSpecies(),
                by: \.theme
            )
            switch self {
            case .freeUser:
                state.entitlement = .notSubscribed
            case .premiumUser:
                state.entitlement = .lifetime
            }
            return state
        }

        var label: String { rawValue }
    }

    enum Theme: String, CaseIterable, Sendable {
        case light, dark
        var colorScheme: ColorScheme { self == .light ? .light : .dark }
        var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
        var label: String { rawValue }
    }

    enum DeviceConfig: String, CaseIterable, Sendable {
        case iPhone, iPad
        var width: CGFloat {
            switch self {
            case .iPhone: return 390
            case .iPad:   return 1024
            }
        }
        var label: String { rawValue }
    }
}

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct EncyclopediaSpeciesDetailSnapshotTests {

    @Test(arguments: SampleSpecies.allCases, Theme.allCases)
    func detailSnapshot(sample: SampleSpecies, theme: Theme) {
        for device in DeviceConfig.allCases {
            let view = SpeciesDetailContent(species: sample.species)
                .frame(width: device.width)
                .background(.background)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(sample.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    enum SampleSpecies: String, CaseIterable, Sendable {
        case freshwaterGoldfish
        case tropicalReefOctopus
        case deepSeaJellyfish

        var species: Species {
            switch self {
            case .freshwaterGoldfish:
                return BundledSpeciesRepository.shared.species(id: "goldfish")!
            case .tropicalReefOctopus:
                return BundledSpeciesRepository.shared.species(id: "octopus")!
            case .deepSeaJellyfish:
                return BundledSpeciesRepository.shared.species(id: "jellyfish")!
            }
        }

        var label: String { rawValue }
    }

    enum Theme: String, CaseIterable, Sendable {
        case light, dark
        var colorScheme: ColorScheme { self == .light ? .light : .dark }
        var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
        var label: String { rawValue }
    }

    enum DeviceConfig: String, CaseIterable, Sendable {
        case iPhone, iPad
        var width: CGFloat {
            switch self {
            case .iPhone: return 390
            case .iPad:   return 1024
            }
        }
        var label: String { rawValue }
    }
}

private struct InertSubscriptionService: SubscriptionService {

    func currentEntitlement() async -> Entitlement {
        await withCheckedContinuation { (_: CheckedContinuation<Entitlement, Never>) in }
    }

    func refreshEntitlements() async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }

    func restorePurchases() async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }
}
#endif
