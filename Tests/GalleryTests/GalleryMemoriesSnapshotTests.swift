#if os(iOS)
import Analytics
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

/// The Gallery's segments and its memories: the whole tab with each segment selected (the
/// segmented control lives in the navigation bar, so these render the screen in its stack), the
/// Memories segment's content with several tanks and with none, and an archived creature's
/// entry with its memories.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct GalleryMemoriesSnapshotTests {

    // MARK: - The tab, per segment

    @Test(arguments: SnapshotLanguage.allCases, GallerySegment.allCases)
    func snapshotSegment(language: SnapshotLanguage, segment: GallerySegment) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.galleryRepository = InertGalleryRepository()
                    $0.galleryStatsRepository = InertGalleryStatsRepository()
                    $0.subscriptionService = InertSubscriptionService()
                    $0.speciesRepository = BundledSpeciesRepository()
                    $0.memoryPhotoRepository = InertMemoryPhotoRepository()
                    $0.analyticsService = AnalyticsServiceImpl(providers: [])
                } operation: {
                    Store(initialState: Self.state(segment: segment)) { GalleryListFeature() }
                }
                let host = UIHostingController(
                    rootView: NavigationStack {
                        GalleryListView(store: store)
                    }
                    // Pinned, as in `snapshotMemories`, or the running tank's day and average
                    // move with the clock and the reference stops matching a day later.
                    .environment(\.galleryMemoriesNow, Self.pinnedNow)
                    .snapshotTankParticlesDisabled()
                    .snapshotGlassDisabled()
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)
                )
                assertSnapshot(
                    of: host,
                    as: .image(
                        on: device.config,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "tab-\(segment.rawValue)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    // MARK: - The Memories segment's content

    enum MemoriesVariant: String, CaseIterable, Sendable {
        /// The running tank and two archived ones: photos with and without a line, two whose
        /// thumbnails have not loaded, a colour morph on one header. Every memory has a photo.
        case severalTanks
        /// No memory anywhere: the one line pointing at the camera on the tank.
        case empty
    }

    @Test(arguments: SnapshotLanguage.allCases, MemoriesVariant.allCases)
    func snapshotMemories(language: SnapshotLanguage, variant: MemoriesVariant) {
        let state = Self.state(segment: .memories, memories: variant == .empty ? [] : Self.memories)
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = GalleryMemoriesContent(
                    album: state.memoryAlbum,
                    thumbnails: [Self.photoID: Self.thumbnail],
                    now: Self.pinnedNow,
                    canAddMemory: state.hasRunningTank
                )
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
                    named: "memories-\(variant.rawValue)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    // MARK: - The entry, with its memories

    @Test(arguments: SnapshotLanguage.allCases)
    func snapshotEntryWithMemories(language: SnapshotLanguage) {
        let entry = GalleryEntryFeature.State(record: Self.goldfishRecord, memories: Self.memories)
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = GalleryEntryContent(
                    record: Self.goldfishRecord,
                    stageIndex: .constant(max(0, Self.goldfishRecord.species.growthStages.count - 1)),
                    memories: entry.memories,
                    thumbnails: [Self.photoID: Self.thumbnail]
                )
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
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
                    named: "entry-memories-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    // MARK: - Fixtures

    private static let catalog = BundledSpeciesRepository()

    private static let runningTank = Tank(
        id: UUID(uuidString: "CCCC0000-0000-0000-0000-000000000001")!,
        startedAt: Date(timeIntervalSince1970: 1_790_000_000),
        tankStartStepsSnapshot: 0,
        tankOrdinal: 3,
        companionSpecies: catalog.species(id: "betta")!,
        companionName: "Siam"
    )

    private static let goldfishRecord: GalleryRecord = {
        let seeded = MockGalleryRepository.seedRecord(speciesID: "goldfish")
        return GalleryRecord(
            id: UUID(uuidString: "CCCC1111-0000-0000-0000-000000000002")!,
            tankID: UUID(uuidString: "CCCC0000-0000-0000-0000-000000000002")!,
            tankOrdinal: 2,
            creatureName: "Goldie",
            species: seeded.species,
            theme: seeded.theme,
            journeyID: seeded.journeyID,
            startedAt: Date(timeIntervalSince1970: 1_788_000_000),
            completedAt: Date(timeIntervalSince1970: 1_789_500_000),
            daysToComplete: 18,
            totalSteps: 50_000,
            seed: 0,
            dailyEffort: [],
            variantID: "shubunkin"
        )
    }()

    private static let octopusRecord: GalleryRecord = {
        let seeded = MockGalleryRepository.seedRecord(speciesID: "octopus")
        return GalleryRecord(
            id: UUID(uuidString: "CCCC1111-0000-0000-0000-000000000003")!,
            tankID: UUID(uuidString: "CCCC0000-0000-0000-0000-000000000003")!,
            tankOrdinal: 1,
            creatureName: "Octavia",
            species: seeded.species,
            theme: seeded.theme,
            journeyID: seeded.journeyID,
            startedAt: Date(timeIntervalSince1970: 1_785_000_000),
            completedAt: Date(timeIntervalSince1970: 1_787_000_000),
            daysToComplete: 23,
            totalSteps: 40_000,
            seed: 0
        )
    }()

    /// The moment the running tank's day and average count to: day 3.
    private static let pinnedNow = runningTank.startedAt.addingTimeInterval(2 * 86_400 + 3_600)

    private static let photoID = UUID(uuidString: "CCCC4444-0000-0000-0000-000000000001")!

    private static let memories: [TankMemory] = [
        TankMemory(
            id: UUID(uuidString: "CCCC5555-0000-0000-0000-000000000001")!,
            tankID: runningTank.id, stageIndex: 0,
            createdAt: Date(timeIntervalSince1970: 1_790_100_000),
            caption: "Walked to the park after work", photoID: photoID
        ),
        TankMemory(
            id: UUID(uuidString: "CCCC5555-0000-0000-0000-000000000002")!,
            tankID: goldfishRecord.tankID, stageIndex: 0,
            createdAt: Date(timeIntervalSince1970: 1_788_100_000),
            caption: "Rainy morning, still went out",
            photoID: UUID(uuidString: "CCCC4444-0000-0000-0000-000000000003")!
        ),
        TankMemory(
            id: UUID(uuidString: "CCCC5555-0000-0000-0000-000000000003")!,
            tankID: goldfishRecord.tankID, stageIndex: 2,
            createdAt: Date(timeIntervalSince1970: 1_788_900_000),
            // Never loaded: the card's placeholder.
            photoID: UUID(uuidString: "CCCC4444-0000-0000-0000-000000000002")!
        ),
        TankMemory(
            id: UUID(uuidString: "CCCC5555-0000-0000-0000-000000000004")!,
            tankID: octopusRecord.tankID, stageIndex: 1,
            createdAt: Date(timeIntervalSince1970: 1_786_000_000),
            caption: "First walk by the sea",
            photoID: UUID(uuidString: "CCCC4444-0000-0000-0000-000000000004")!
        ),
    ]

    private static func state(
        segment: GallerySegment,
        memories: [TankMemory] = memories
    ) -> GalleryListFeature.State {
        var state = GalleryListFeature.State()
        // Value-backed, so the persisted keys other suites read are never written.
        state.$rememberedSegment = Shared(value: segment)
        state.$tankMemories = Shared(value: memories)
        state.$currentTank = Shared(value: runningTank)
        // The running tank's steps so far: "Day 3 · 5,800 steps a day".
        state.$currentLifetimeSteps = Shared(value: 17_400)
        state.$entitlement = Shared(value: .lifetime)
        state.stats = MockGalleryStatsRepository.stats
        state.catalog = catalog.allSpecies()
        state.records = [goldfishRecord, octopusRecord]
        return state
    }

    /// A drawn stand-in for a thumbnail, so the baselines never depend on a real photo.
    private static let thumbnail: Data = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 225), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 225))
            UIColor.systemGreen.setFill()
            context.fill(CGRect(x: 0, y: 150, width: 300, height: 75))
        }
        return image.pngData()!
    }()
}
#endif
