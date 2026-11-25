#if os(iOS)
import AppDependencies
import Foundation
import Models
import Testing
import UIKit

@testable import SharedUI

/// The share payload is text + image, and the text is the higher-leverage half:
/// a composer that opens pre-filled is one the user posts from, where a blank
/// one gets abandoned. These lock the caption's contract.
///
/// Assertions are structural (does it resolve, does it name the creature, does
/// it carry the brand tag) rather than exact-string. Pinning the English
/// sentence would turn the first added locale into a test failure, while the
/// "didn't come back as the raw key" check is what actually catches a missing
/// or misspelled catalog entry — the real failure mode.
@Suite
struct ShareCaptionTests {

    @Test("the in-progress caption resolves, names the creature, and carries the brand hashtag")
    func progressCaption() {
        let caption = SharingServiceImpl.caption(for: .tankProgress(Self.progressData))

        #expect(caption.contains("Goldie"))
        #expect(caption.contains("#Pixfin"))
        // The day number is what makes it a progress report rather than a
        // generic post — it has to survive interpolation.
        #expect(caption.contains("3"))
        #expect(!caption.contains("Share.Caption"), "caption fell through to the raw key")
    }

    @Test("the completion caption resolves, names the creature, and carries the brand hashtag")
    func completionCaption() {
        let caption = SharingServiceImpl.caption(
            for: .creaturePortrait(Self.record, stageIndex: 4, scene: nil)
        )

        #expect(caption.contains("Goldie"))
        #expect(caption.contains("#Pixfin"))
        #expect(!caption.contains("Share.Caption"), "caption fell through to the raw key")
    }

    @Test("the roster caption resolves, states the lifetime total, and carries the brand hashtag")
    func rosterCaption() {
        let caption = SharingServiceImpl.caption(
            for: .creatureRoster(
                creatures: [RosterShareCreature(id: UUID(), name: "Goldie", species: Self.goldfish)],
                total: 42
            )
        )

        // The TOTAL is the claim, not the number of cells the card drew.
        #expect(caption.contains("42"))
        #expect(caption.contains("#Pixfin"))
        #expect(!caption.contains("Share.Caption"), "caption fell through to the raw key")
    }

    @Test("the plan caption resolves, names the plan by its goal, and carries the brand hashtag")
    func planCaption() {
        let caption = SharingServiceImpl.caption(for: .progressSummary(Self.planData))

        // The goal is the claim, grouped the way the reader's locale writes it - never the bare
        // "5300" an integer format specifier would print.
        #expect(caption.contains(5_300.formatted()))
        #expect(caption.contains("#Pixfin"))
        #expect(!caption.contains("Share.Caption"), "caption fell through to the raw key")
    }

    @Test("the memory caption resolves, states the day's steps grouped, and carries the brand hashtag")
    func memoryCaption() {
        let caption = SharingServiceImpl.caption(for: .memory(Self.memoryData))

        #expect(caption.contains(8_412.formatted()))
        #expect(caption.contains("#Pixfin"))
        // The line is the reader's to write under their post, never pre-filled for them.
        #expect(!caption.contains("Walked to the park"))
        #expect(!caption.contains("Share.Caption"), "caption fell through to the raw key")
    }

    @Test("a memory shared without steps (Health unreadable) is captioned with the tag alone, never a zero")
    func memoryCaptionWithoutSteps() {
        var data = Self.memoryData
        data.steps = nil
        #expect(SharingServiceImpl.caption(for: .memory(data)) == "#Pixfin")
    }

    @Test("no caption smuggles in a URL — a link would let some share targets swap the card for an unfurl")
    func captionsCarryNoURL() {
        let captions = [
            SharingServiceImpl.caption(for: .tankProgress(Self.progressData)),
            SharingServiceImpl.caption(for: .creaturePortrait(Self.record, stageIndex: 4, scene: nil)),
            SharingServiceImpl.caption(
                for: .creatureRoster(
                    creatures: [RosterShareCreature(id: UUID(), name: "Goldie", species: Self.goldfish)],
                    total: 42
                )
            ),
            SharingServiceImpl.caption(for: .progressSummary(Self.planData)),
            SharingServiceImpl.caption(for: .memory(Self.memoryData)),
        ]
        for caption in captions {
            #expect(!caption.lowercased().contains("http"))
            #expect(!caption.lowercased().contains("apps.apple.com"))
        }
    }

    // MARK: Renders

    @Test("every share content renders an image in both aspects, at 1080 px wide")
    @MainActor
    func rendersBothFormats() {
        let contents: [ShareContent] = [
            .tankProgress(Self.progressData),
            .creaturePortrait(Self.record, stageIndex: 4, scene: Self.scene),
            .creatureRoster(
                creatures: (0..<6).map {
                    RosterShareCreature(id: UUID(), name: "Creature \($0)", species: Self.goldfish)
                },
                total: 6
            ),
            .progressSummary(Self.planData),
            .memory(Self.memoryData),
        ]
        for content in contents {
            for format in ShareCardFormat.allCases {
                guard let image = SharingServiceImpl.renderImage(for: content, format: format) else {
                    Issue.record("no image rendered for \(content) at \(format)")
                    continue
                }
                // Authored in points, rendered at scale 3.
                #expect(image.size.width == format.size.width)
                #expect(image.size.height == format.size.height)
                #expect(image.scale == 3)
            }
        }
    }

    // MARK: Share-sheet payload

    @Test("the activity payload leads with a metadata-carrying image source, then the caption")
    @MainActor
    func activityItemsLeadWithTheCard() {
        let image = UIImage(systemName: "fish.fill")!
        let items = SharingServiceImpl.activityItems(image: image, caption: "Goldie is all grown up #Pixfin")

        #expect(items.count == 2)
        // Order is the fix, not a detail: the share sheet builds its header
        // from the first item that can describe itself, and a bare String
        // can't — a caption-first payload showed a generic text-document icon
        // instead of the card.
        #expect(items.first is ShareCardItemSource)
        #expect(items.last as? String == "Goldie is all grown up #Pixfin")
    }

    @Test("the image source advertises an image (not text) and carries link metadata with the card")
    @MainActor
    func activityItemSourceSuppliesMetadata() {
        let image = UIImage(systemName: "fish.fill")!
        let source = ShareCardItemSource(image: image, title: "3 creatures raised in Pixfin #Pixfin")
        // `UIActivityViewController` is never presented — the source's contract
        // is what the sheet reads, and it's callable directly.
        let controller = UIActivityViewController(activityItems: [], applicationActivities: nil)

        // The placeholder decides which activities get offered, so it has to be
        // the image's type rather than the caption's.
        #expect(source.activityViewControllerPlaceholderItem(controller) is UIImage)
        #expect(source.activityViewController(controller, itemForActivityType: nil) is UIImage)

        let metadata = source.activityViewControllerLinkMetadata(controller)
        #expect(metadata?.title == "3 creatures raised in Pixfin #Pixfin")
        // Both providers: which one the header reads has moved between iOS
        // versions, so a missing one is a silently blank preview.
        #expect(metadata?.imageProvider != nil)
        #expect(metadata?.iconProvider != nil)
    }

    // MARK: Fixtures

    static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    /// A real journey scene rather than `nil`, so the render test exercises the
    /// water backdrop — gradient, light rays and the static particle field —
    /// rather than only the flat-gradient fallback. This is the assertion that
    /// the `Canvas` field renders through `ImageRenderer` at all, which is the
    /// whole premise of drawing particles on a card.
    static let scene = JourneyScene(
        journey: BundledJourneyRepository().journey(
            id: BundledJourneyRepository.JourneyID.freshwaterDrift
        )!,
        progress: 0.4
    )

    /// A first tank's 40,000 steps over the 5-stage goldfish's 4 growth segments;
    /// 22,400 of them is segment 2, a juvenile.
    static let progressData = TankProgressShareData(
        creatureName: "Goldie",
        species: goldfish,
        theme: .freshwater,
        stageIndex: 2,
        dayNumber: 3,
        stepDelta: 22_400,
        stepBudget: 40_000,
        segmentsPerBar: 4,
        todaySteps: 5_888,
        scene: scene
    )

    /// A plan two weeks along: 5,300 a day, 1,200 more than before it, seven goals met, and a
    /// juvenile goldfish.
    static let planData = ProgressShareData(
        goal: 5_300,
        rise: 1_200,
        bar: .fromStart(start: 4_800, target: 8_000, fraction: 0.15625),
        goalsMet: .init(
            count: 7,
            // Monday to Wednesday met, Thursday - today - 60% of the way, and three days to come.
            week: (18...24).map { day in
                .init(
                    day: DayKey(year: 2026, month: 5, day: day),
                    fraction: day < 21 ? 1 : (day == 21 ? 0.6 : 0),
                    isMet: day < 21,
                    isToday: day == 21
                )
            }
        ),
        companion: .init(name: "Goldie", species: goldfish, stageIndex: 2)
    )

    /// A memory with its photo (a small drawn picture: the card decodes whatever the viewer
    /// held), its line and the day's steps.
    static let memoryData = MemoryShareData(
        photo: UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }.pngData()!,
        caption: "Walked to the park after work",
        date: Date(timeIntervalSince1970: 1_778_025_600),
        steps: 8_412,
        theme: .freshwater,
        scene: scene
    )

    static let record = GalleryRecord(
        id: UUID(uuidString: "FECA0000-0000-0000-0000-000000000011")!,
        tankID: UUID(uuidString: "FECA0000-0000-0000-0000-0000000000B1")!,
        tankOrdinal: 1,
        creatureName: "Goldie",
        species: goldfish,
        theme: .freshwater,
        startedAt: Date(timeIntervalSince1970: 1_778_025_600),
        completedAt: Date(timeIntervalSince1970: 1_778_025_600),
        daysToComplete: 5,
        totalSteps: 52_000,
        seed: 0
    )
}
#endif
