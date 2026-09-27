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
            for device in language.devices(for: theme) {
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
        /// Nothing raised: every one of the 32 slots is a silhouette, so this is
        /// the layout a brand-new user actually sees - and the one the old
        /// creature grid could only render as an empty-state placeholder.
        case emptyCollection
        /// Exactly one creature, one day active: the gallery the moment a user's
        /// first tank archives, which every user passes through and no other
        /// variant depicts. It is also the only place either header pill renders
        /// its SINGULAR caption - "1 Creature raised", "1 Day active" - and the
        /// plural rule is what this variant was added to hold: the same defect
        /// shipped on the Stats screen's copy of this count, where a fixed
        /// caption under a "1" read "1 / Days active".
        case firstCreature
        /// Three creatures for a non-subscriber: Freshwater filled and the other
        /// four biomes drawn as reachable silhouettes. They used to draw locked,
        /// with a "Premium" badge on each section; nothing past the hard paywall
        /// is locked now, so this renders exactly as `partialSubscribed` does and
        /// is the guard that it keeps doing so.
        case partialFree
        /// The same three creatures with a subscription.
        case partialSubscribed
        /// Four creatures for a non-subscriber - past the three the free gallery
        /// cap used to keep, which is where its banner appeared. The guard that
        /// no banner and no veil come back.
        case cappedFree
        /// Every species collected: the "done" state, where the header's nudge
        /// line disappears because there is nothing closest left.
        case fullSubscribed

        var state: GalleryListFeature.State {
            var state = GalleryListFeature.State()
            state.stats = MockGalleryStatsRepository.stats
            // The grid draws the catalog, not the roster, so every variant needs
            // it - including the empty one, which is the whole point.
            state.catalog = BundledSpeciesRepository().allSpecies()
            switch self {
            case .emptyCollection:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.records = []
            case .firstCreature:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.records = Self.freshwaterRecords(count: 1)
                // Overrides the shared 38-day fixture: this variant is the singular
                // of both header pills, and days-active has to be 1 to be one of them.
                state.stats = GalleryStats(
                    lifetimeSteps: 8_400,
                    daysActiveCount: 1
                )
            case .partialFree:
                state.$entitlement.withLock { $0 = .notSubscribed }
                state.records = Self.freshwaterRecords(count: 3)
            case .partialSubscribed:
                state.$entitlement.withLock { $0 = .lifetime }
                state.records = Self.freshwaterRecords(count: 3)
            case .cappedFree:
                state.$entitlement.withLock { $0 = .notSubscribed }
                // Four creatures across three species, every Freshwater slot
                // filled.
                state.records = Self.freshwaterRecords(count: 3)
                    + [Self.record(speciesID: "goldfish", index: 3)]
            case .fullSubscribed:
                state.$entitlement.withLock { $0 = .lifetime }
                state.records = MockGalleryRepository.seed
            }
            return state
        }

        /// One creature of each free species, oldest first.
        private static func freshwaterRecords(count: Int) -> [GalleryRecord] {
            ["goldfish", "betta", "guppy"]
                .prefix(count)
                .enumerated()
                .map { index, id in record(speciesID: id, index: index) }
        }

        private static func record(speciesID: String, index: Int) -> GalleryRecord {
            let seeded = MockGalleryRepository.seedRecord(speciesID: speciesID)
            return GalleryRecord(
                id: UUID(uuidString: "BBBB0000-0000-0000-0000-\(String(format: "%012d", index))")!,
                tankID: seeded.tankID,
                tankOrdinal: index + 1,
                creatureName: seeded.creatureName,
                species: seeded.species,
                theme: seeded.theme,
                journeyID: seeded.journeyID,
                startedAt: seeded.startedAt,
                completedAt: Date(timeIntervalSince1970: TimeInterval(index + 1) * 86_400),
                daysToComplete: seeded.daysToComplete,
                totalSteps: seeded.totalSteps,
                seed: seeded.seed
            )
        }

        var label: String { rawValue }
    }
}
#endif
