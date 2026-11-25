#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import MemoryUI
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import CreatureDetail

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct CreatureDetailSnapshotTests {

    /// Fixture: a mid-progress goldfish tank — "Goldie," ~Day 3 worth of
    /// effort, juvenile stage (growth segment 2 of 4 for a 5-stage goldfish:
    /// 26,400 of a first tank's 40,000 steps). Pulled from the bundled species
    /// catalog by id so the sprite resolver finds a real asset rather than
    /// falling through to the SF Symbol.
    private static let tank: Tank = {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        // The snapshot view takes `stepsSoFar` and the stage directly (see
        // below), so the tank carries no progress of its own.
        return Tank(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            // A few days before the memories below, so their cards read "Day 3 with Goldie"
            // and on rather than counting from 1970. Every other view here is handed its day
            // count and steps, so nothing else reads it.
            startedAt: Date(timeIntervalSince1970: 1_789_800_000),
            tankStartStepsSnapshot: 12_500,
            tankOrdinal: 1,
            companionSpecies: species,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: 5,
            companionName: "Goldie"
        )
    }()

    /// Rename-textfield render states. Each variant pins a specific
    /// `draftName` value so the snapshot exercises a distinct visual mode
    /// of the rename affordance — the default-name "looks like a label"
    /// path, the mid-rename "user is typing" path, and the cleared-field
    /// path that reveals the species-id placeholder underneath.
    enum RenameVariant: String, CaseIterable, Sendable {
        /// Field shows the species' chosen name unchanged — the steady
        /// state before the user touches the field.
        case unchanged
        /// Field shows a new name the user has typed but not yet committed.
        case midRename
        /// Field shows nothing — the species-id-lowercase placeholder
        /// ("goldfish") renders in muted color underneath.
        case empty

        var draftName: String {
            switch self {
            case .unchanged: return "Goldie"
            case .midRename: return "Bubbles"
            case .empty:     return ""
            }
        }

        var label: String { rawValue }
    }

    @Test(arguments: RenameVariant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: RenameVariant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = CreatureDetailContent(
                    tank: Self.tank,
                    variantID: nil,
                    stageIndex: 2,
                    draftName: .constant(variant.draftName),
                    stepsSoFar: 26_400,
                    daysOnTank: 3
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
                    named: "goldfish-\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The colour row that opens the colour-morph sheet, under the species caption: on a
    /// canonical creature it counts the morphs on offer; on one wearing a morph it names it,
    /// and the hero, the caption and the thumbnail all draw that morph.
    @Test(arguments: SnapshotLanguage.allCases, [nil, "shubunkin"] as [String?])
    func snapshotMorphRow(language: SnapshotLanguage, variantID: String?) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = CreatureDetailContent(
                    tank: Self.tank,
                    variantID: variantID,
                    stageIndex: 2,
                    draftName: .constant("Goldie"),
                    morphChoiceCount: 5,
                    stepsSoFar: 26_400,
                    daysOnTank: 3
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
                    named: "goldfish-morph-row-\(variantID ?? "canonical")-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The Memories section under the stats: three cards in stage order (a photo with a line,
    /// a line kept without a photo (as only memories from before a photo was required are, still
    /// drawn), and a photo whose thumbnail could not be read), or, on a
    /// running tank that has none, the line saying how one is made.
    @Test(arguments: SnapshotLanguage.allCases, [true, false])
    func snapshotMemories(language: SnapshotLanguage, hasMemories: Bool) {
        let memories = hasMemories ? Self.memories : []
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = CreatureDetailContent(
                    tank: Self.tank,
                    variantID: nil,
                    stageIndex: 2,
                    draftName: .constant("Goldie"),
                    showsMemories: true,
                    memories: memories,
                    thumbnails: [Self.photoID: Self.thumbnail],
                    stepsSoFar: 26_400,
                    daysOnTank: 3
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
                    named: "goldfish-memories-\(hasMemories ? "cards" : "empty")-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// A memory full screen: a photo with its line, a line kept without a photo (from before a
    /// photo was required), a photo still being read with no thumbnail to stand in, and a
    /// thumbnail standing in for a full-size photo only iCloud has, offline, with its line.
    @Test(arguments: SnapshotLanguage.allCases, ViewerVariant.allCases)
    func snapshotMemoryViewerPage(language: SnapshotLanguage, variant: ViewerVariant) {
        for device in language.devices(for: .light) {
            let host = UIHostingController(
                rootView: MemoryViewerPage(
                    tankStartedAt: Self.tank.startedAt,
                    memory: variant.memory,
                    photo: variant == .photo ? Self.thumbnail : nil,
                    thumbnail: variant == .offline ? Self.thumbnail : nil,
                    photoNeedsConnection: variant == .offline
                )
                .background(Color.black)
                .environment(\.colorScheme, .dark)
                .snapshotLanguage(language)
            )
            assertSnapshot(
                of: host,
                as: .image(on: device.config),
                named: "memory-viewer-\(variant.rawValue)-\(device.label)",
                language: language
            )
        }
    }

    enum ViewerVariant: String, CaseIterable, Sendable {
        case photo, lineOnly, loading, offline

        var memory: TankMemory {
            switch self {
            case .photo, .offline: CreatureDetailSnapshotTests.memories[0]
            case .lineOnly: CreatureDetailSnapshotTests.memories[1]
            case .loading: CreatureDetailSnapshotTests.memories[2]
            }
        }
    }

    private static let photoID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!

    private static let memories: [TankMemory] = [
        TankMemory(
            id: UUID(uuidString: "55555555-5555-5555-5555-555555555551")!,
            tankID: tank.id, stageIndex: 0,
            createdAt: Date(timeIntervalSince1970: 1_790_000_000),
            caption: "Walked to the park after work", photoID: photoID
        ),
        TankMemory(
            id: UUID(uuidString: "55555555-5555-5555-5555-555555555552")!,
            tankID: tank.id, stageIndex: 1,
            createdAt: Date(timeIntervalSince1970: 1_790_172_800),
            caption: "Rainy morning, still went out"
        ),
        TankMemory(
            id: UUID(uuidString: "55555555-5555-5555-5555-555555555553")!,
            tankID: tank.id, stageIndex: 2,
            createdAt: Date(timeIntervalSince1970: 1_790_345_600),
            photoID: UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        ),
    ]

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
