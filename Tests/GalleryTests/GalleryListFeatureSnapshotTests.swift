#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Gallery

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct GalleryListFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.galleryRepository = InertGalleryRepository()
                $0.galleryStatsRepository = InertGalleryStatsRepository()
                $0.subscriptionService = InertSubscriptionService()
            } operation: {
                Store(
                    initialState: variant.state,
                    reducer: { GalleryListFeature() }
                )
            }
            let view = GalleryListContent(store: store)
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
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
        case empty
        case threeRecordsFree
        case fullSeedSubscribed
        case fullSeedFree

        var state: GalleryListFeature.State {
            var state = GalleryListFeature.State()
            state.stats = MockGalleryStatsRepository.stats
            switch self {
            case .empty:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.records = []
            case .threeRecordsFree:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.records = Array(MockGalleryRepository.seed.prefix(3))
            case .fullSeedSubscribed:
                state.$entitlement.withLock { $0 = .lifetime }
                state.records = MockGalleryRepository.seed
            case .fullSeedFree:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.records = MockGalleryRepository.seed
            }
            return state
        }

        var label: String { rawValue }
    }
}
#endif
