import Foundation
import Models
import Testing

@testable import SharedUI

/// What a memory's share card is built from: the picture the viewer holds (full size before the
/// thumbnail), the memory's line and date, and where on its journey's water the creature was at
/// that stage. The day's steps are read by the share, not here.
@Suite
struct MemoryShareDataTests {

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    private static let photoID = UUID(uuidString: "BEEF0000-0000-0000-0000-000000000001")!
    /// Kept late on its third calendar day.
    private static func memory(caption: String? = "Park") -> TankMemory {
        TankMemory(
            id: UUID(uuidString: "BEEF0000-0000-0000-0000-0000000000AA")!,
            tankID: UUID(uuidString: "BEEF0000-0000-0000-0000-0000000000BB")!,
            stageIndex: 1,
            createdAt: Date(timeIntervalSince1970: 2 * 86_400 + 23 * 3_600),
            caption: caption,
            photoID: photoID
        )
    }

    private static func make(
        _ memory: TankMemory, photos: [UUID: Data] = [:], thumbnails: [UUID: Data] = [:]
    ) -> MemoryShareData? {
        MemoryShareData.make(
            memory: memory,
            theme: species.theme,
            scene: nil,
            photos: photos,
            thumbnails: thumbnails
        )
    }

    @Test("the full-size photo goes on the card before the thumbnail")
    func prefersFullSize() {
        let data = Self.make(Self.memory(), photos: [Self.photoID: Data([2])], thumbnails: [Self.photoID: Data([1])])
        #expect(data == MemoryShareData(
            photo: Data([2]),
            caption: "Park",
            date: Self.memory().createdAt,
            steps: nil,
            theme: .freshwater,
            scene: nil
        ))
    }

    @Test("with only the thumbnail read, the thumbnail goes on the card")
    func fallsBackToThumbnail() {
        let data = Self.make(Self.memory(), thumbnails: [Self.photoID: Data([1])])
        #expect(data?.photo == Data([1]))
    }

    @Test("a memory with a photo nothing of which is read has no card, and Share waits")
    func nothingReadIsNoCard() {
        #expect(Self.make(Self.memory()) == nil)
        #expect(!MemoryShareData.canShare(Self.memory(), photos: [:], thumbnails: [:]))
        #expect(MemoryShareData.canShare(Self.memory(), photos: [:], thumbnails: [Self.photoID: Data([1])]))
    }

    @Test("the water is where the creature was at the memory's stage, from the start to the end of the journey")
    func journeyProgressFollowsTheStage() {
        #expect(MemoryShareData.journeyProgress(species: Self.species, stageIndex: 0) == 0.0)
        #expect(MemoryShareData.journeyProgress(species: Self.species, stageIndex: 1) == 0.5)
        #expect(MemoryShareData.journeyProgress(species: Self.species, stageIndex: 2) == 1.0)
        // Out of range clamps rather than running off the journey.
        #expect(MemoryShareData.journeyProgress(species: Self.species, stageIndex: 9) == 1.0)
    }
}
