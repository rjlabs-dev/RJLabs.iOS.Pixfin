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

@testable import Gallery

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct GalleryListFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.galleryStatsRepository = MockGalleryStatsRepository.shared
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
        case sixRecordsSubscribed
        case sixRecordsFree

        var state: GalleryListFeature.State {
            var state = GalleryListFeature.State()
            state.stats = MockGalleryStatsRepository.stats
            switch self {
            case .empty:
                state.entitlement = .notSubscribed
                state.$galleryRecords.withLock { $0 = [] }
            case .threeRecordsFree:
                state.entitlement = .notSubscribed
                state.$galleryRecords.withLock { $0 = Array(MockGalleryRepository.seed.prefix(3)) }
            case .sixRecordsSubscribed:
                state.entitlement = .lifetime
                state.$galleryRecords.withLock { $0 = MockGalleryRepository.seed }
            case .sixRecordsFree:
                state.entitlement = .notSubscribed
                state.$galleryRecords.withLock { $0 = MockGalleryRepository.seed }
            }
            return state
        }

        var label: String { rawValue }
    }
}
#endif
