#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Gallery

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct GalleryListFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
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
                // Render the content over the same "Open Water" backdrop the live
                // ScrollView mounts, so baselines catch the scene + over-water
                // caption colors. Particles are gated off (SKScene is
                // nondeterministic offscreen) — only the gradient + twilight rays
                // render — and glass falls back to its opaque panel; the
                // `sceneOverlayBackdrop` flag drives the dark/light caption choice.
                let view = GalleryListContent(store: store)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                    .frame(width: device.width)
                    .background { GalleryBackground() }
                    .sceneOverlayBackdrop(brightInLightMode: true)
                    .snapshotTankParticlesDisabled()
                    .snapshotGlassDisabled()
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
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
                // The free-cap layout is read off three real sprites. That used
                // to mean filtering the seed to the illustrated subset, because
                // it led with whichever roster landed last and that roster's art
                // was still pending; every species has art now, so the plain
                // seed's first three are real sprites.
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
