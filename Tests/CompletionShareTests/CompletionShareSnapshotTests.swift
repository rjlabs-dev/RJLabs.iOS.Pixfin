#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import CompletionShare

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct CompletionShareSnapshotTests {

    /// The picker on a memory's card (its photo under the day's steps) and on the portrait's,
    /// the last page.
    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshotPicker(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.memoryPhotoRepository = InertMemoryPhotoRepository()
                    $0.healthKitService = InertHealthKitService()
                    $0.journeyRepository = BundledJourneyRepository()
                    $0.sharingService = InertSharingService()
                    $0.analyticsService = InertAnalyticsService()
                    // Loading reads each memory's steps for its day, which needs a calendar.
                    $0.calendar = {
                        var calendar = Calendar(identifier: .gregorian)
                        calendar.timeZone = TimeZone(identifier: "UTC")!
                        return calendar
                    }()
                } operation: {
                    Store(initialState: variant.state) { CompletionShareFeature() }
                }
                let host = UIHostingController(
                    rootView: CompletionShareView(store: store)
                        .snapshotLanguage(language)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                        .snapshotTankParticlesDisabled()
                )
                host.overrideUserInterfaceStyle = theme.uiStyle

                assertSnapshot(
                    of: host,
                    as: .image(on: device.config, traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)),
                    named: "picker-\(variant.rawValue)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case memory
        case portrait

        private static let species = Species(
            id: "goldfish",
            theme: .freshwater,
            scientificName: "Carassius auratus",
            conservationStatus: .leastConcern,
            growthStages: [
                GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
                GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
            ],
            symbolPlaceholder: "fish.fill"
        )

        private static let tankID = UUID(0)
        private static let journeyID = BundledJourneyRepository.JourneyID.freshwaterDrift

        var state: CompletionShareFeature.State {
            let record = GalleryRecord(
                id: UUID(1),
                tankID: Self.tankID,
                tankOrdinal: 3,
                creatureName: "Goldie",
                species: Self.species,
                theme: Self.species.theme,
                journeyID: Self.journeyID,
                startedAt: Date(timeIntervalSince1970: 1_767_225_600),
                completedAt: Date(timeIntervalSince1970: 1_767_225_600 + 9 * 86_400),
                daysToComplete: 10,
                totalSteps: 60_000,
                seed: 0
            )
            let memories = [
                TankMemory(id: UUID(2), tankID: Self.tankID, stageIndex: 0,
                           createdAt: Date(timeIntervalSince1970: 1_767_225_600 + 2 * 86_400),
                           caption: "Took the long way home by the river", photoID: UUID(12)),
                TankMemory(id: UUID(3), tankID: Self.tankID, stageIndex: 1,
                           createdAt: Date(timeIntervalSince1970: 1_767_225_600 + 6 * 86_400),
                           photoID: UUID(13)),
            ]
            let repository = BundledJourneyRepository()
            var state = CompletionShareFeature.State(
                record: record,
                memories: memories,
                portraitScene: repository.scene(journeyID: Self.journeyID, theme: Self.species.theme, progress: 1)
            )
            for memory in memories {
                state.memoryScenes[memory.id] = repository.scene(
                    journeyID: Self.journeyID,
                    theme: Self.species.theme,
                    progress: MemoryShareData.journeyProgress(species: Self.species, stageIndex: memory.stageIndex)
                )
                state.thumbnails[memory.photoID] = Self.photo
                state.steps[memory.id] = .some(8_412)
            }
            if self == .portrait {
                state.selection = .portrait
            }
            return state
        }

        /// A drawn stand-in for a camera photo, so the baselines never depend on a real one.
        static let photo: Data = {
            let size = CGSize(width: 600, height: 450)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor.systemTeal.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                UIColor.systemYellow.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 400, y: 60, width: 110, height: 110))
                UIColor.systemGreen.setFill()
                context.fill(CGRect(x: 0, y: 310, width: size.width, height: 140))
            }
            return image.pngData()!
        }()
    }
}
#endif
