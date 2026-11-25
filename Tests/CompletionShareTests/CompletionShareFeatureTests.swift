import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Testing

@testable import CompletionShare

@MainActor
struct CompletionShareFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    private static let tankID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
    private static let journeyID = BundledJourneyRepository.JourneyID.freshwaterDrift

    private static let record = GalleryRecord(
        id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
        tankID: tankID,
        tankOrdinal: 3,
        creatureName: "Goldie",
        species: species,
        theme: species.theme,
        journeyID: journeyID,
        startedAt: Date(timeIntervalSince1970: 0),
        completedAt: Date(timeIntervalSince1970: 5 * 86_400),
        daysToComplete: 6,
        totalSteps: 60_000,
        seed: 0
    )

    /// Kept on day `day` (1970-01-0`day + 1`, UTC), with photo `10 + id`.
    private static func memory(_ id: Int, day: Int, stage: Int, caption: String? = nil) -> TankMemory {
        TankMemory(
            id: UUID(id), tankID: tankID, stageIndex: stage,
            createdAt: Date(timeIntervalSince1970: TimeInterval(day) * 86_400 + 3_600),
            caption: caption, photoID: UUID(10 + id)
        )
    }

    private static let first = memory(1, day: 1, stage: 0, caption: "Park")
    private static let second = memory(2, day: 3, stage: 1)

    private static let portraitScene = BundledJourneyRepository().scene(
        journeyID: journeyID, theme: species.theme, progress: 1
    )

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private static func scene(_ memory: TankMemory) -> JourneyScene? {
        BundledJourneyRepository().scene(
            journeyID: journeyID,
            theme: species.theme,
            progress: MemoryShareData.journeyProgress(species: species, stageIndex: memory.stageIndex)
        )
    }

    private static func makeStore(
        state: CompletionShareFeature.State = CompletionShareFeature.State(
            record: record, memories: [first, second], portraitScene: portraitScene
        ),
        photos: any MemoryPhotoRepository = UnimplementedMemoryPhotoRepository(),
        sharer: any SharingService = UnimplementedSharingService(),
        health: DayStepsHealthKitService = DayStepsHealthKitService(steps: 8_412),
        recorder: RecordingAnalyticsProvider
    ) -> TestStoreOf<CompletionShareFeature> {
        TestStore(initialState: state) {
            CompletionShareFeature()
        } withDependencies: {
            $0.memoryPhotoRepository = photos
            $0.sharingService = sharer
            $0.healthKitService = health
            $0.journeyRepository = BundledJourneyRepository()
            $0.calendar = utcCalendar
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
    }

    /// The picker with both memories' thumbnails and steps read, as after its load.
    private static func loadedState(steps: [TankMemory.ID: Int?] = [UUID(1): 8_412, UUID(2): 8_412])
        -> CompletionShareFeature.State {
        var state = CompletionShareFeature.State(record: record, memories: [first, second], portraitScene: portraitScene)
        state.memoryScenes = [first.id: scene(first)!, second.id: scene(second)!]
        state.thumbnails = [first.photoID: Data([1]), second.photoID: Data([2])]
        state.steps = steps
        return state
    }

    @Test("the pages are the memories in the order kept, then the portrait; the first memory is on screen")
    func cardsAreMemoriesThenPortrait() {
        let state = CompletionShareFeature.State(record: Self.record, memories: [Self.first, Self.second],
                                                 portraitScene: Self.portraitScene)
        #expect(state.cards == [.memory(UUID(1)), .memory(UUID(2)), .portrait])
        #expect(state.selectedCard == .memory(UUID(1)))
    }

    @Test("opening reads each memory's water, its thumbnail and its day's steps, then the card on screen's photo")
    func onLoadReadsEverythingTheCardsDraw() async {
        let recorder = RecordingAnalyticsProvider()
        let health = DayStepsHealthKitService(steps: 8_412)
        let photos = PhotoStub(
            thumbnails: [UUID(11): Data([1]), UUID(12): Data([2])],
            photos: [UUID(11): Data([9])]
        )
        let store = Self.makeStore(photos: photos, health: health, recorder: recorder)

        await store.send(.onLoad) {
            $0.memoryScenes = [Self.first.id: Self.scene(Self.first)!, Self.second.id: Self.scene(Self.second)!]
        }
        await store.receive(\.thumbnailLoaded) { $0.thumbnails[UUID(11)] = Data([1]) }
        await store.receive(\.thumbnailLoaded) { $0.thumbnails[UUID(12)] = Data([2]) }
        await store.receive(\.stepsLoaded) { $0.steps[UUID(1)] = .some(8_412) }
        await store.receive(\.stepsLoaded) { $0.steps[UUID(2)] = .some(8_412) }
        await store.receive(\.photoLoaded) { $0.photos[UUID(11)] = Data([9]) }
        await store.finish()

        // Each memory's whole calendar day.
        #expect(await health.windows == [
            Date(timeIntervalSince1970: 86_400)...Date(timeIntervalSince1970: 2 * 86_400),
            Date(timeIntervalSince1970: 3 * 86_400)...Date(timeIntervalSince1970: 4 * 86_400),
        ])
        #expect(await recorder.commands == [])
    }

    @Test("a swipe to a memory reads its photo the first time only; the portrait reads nothing")
    func swipeReadsPhotoOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let photos = PhotoStub(photos: [UUID(12): Data([8])])
        let store = Self.makeStore(state: Self.loadedState(), photos: photos, recorder: recorder)

        await store.send(.binding(.set(\.selection, .memory(UUID(2))))) { $0.selection = .memory(UUID(2)) }
        await store.receive(\.photoLoaded) { $0.photos[UUID(12)] = Data([8]) }
        await store.send(.binding(.set(\.selection, .portrait))) { $0.selection = .portrait }
        await store.send(.binding(.set(\.selection, .memory(UUID(2))))) { $0.selection = .memory(UUID(2)) }
        await store.finish()

        #expect(await photos.photoReads == [UUID(12)])
        #expect(await recorder.commands == [])
    }

    @Test("Share on a memory shares its card as drawn, under the day's steps, and reports memory_share_tapped from the completed tank")
    func shareMemory() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let health = DayStepsHealthKitService(steps: 1)
        var state = Self.loadedState()
        state.photos = [Self.first.photoID: Data([9])]
        let store = Self.makeStore(state: state, sharer: sharer, health: health, recorder: recorder)

        await store.send(.shareTapped)
        await store.finish()

        // The full size over the thumbnail, the steps already read (Health is not asked again).
        #expect(await sharer.shared == [.memory(MemoryShareData(
            photo: Data([9]), caption: "Park", date: Self.first.createdAt, steps: 8_412,
            theme: Self.species.theme, scene: Self.scene(Self.first)
        ))])
        #expect(await health.windows == [])
        #expect(await recorder.commands == [
            .track(.init(id: .memoryShareTapped, properties: [
                .hasCaption:         .bool(true),
                .source:             .string("completed_tank"),
                .tankId:             .string(Self.tankID.uuidString),
                .speciesId:          .string("goldfish"),
                .journeyId:          .string(Self.journeyID),
                .creatureStage:      .string("hatchling"),
                .creatureStageIndex: .int(0),
            ])),
        ])
    }

    @Test("Share on a memory whose steps are still being read reads them first; a day with none leaves them out")
    func shareMemoryReadsStepsNotYetRead() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let health = DayStepsHealthKitService(steps: 5_000)
        var state = Self.loadedState(steps: [UUID(1): .some(nil)])
        state.selection = .memory(UUID(2))
        let store = Self.makeStore(state: state, photos: PhotoStub(), sharer: sharer, health: health,
                                   recorder: recorder)

        await store.send(.shareTapped)
        await store.finish()
        await store.send(.binding(.set(\.selection, .memory(UUID(1))))) { $0.selection = .memory(UUID(1)) }
        // The first memory's photo is read as its page is shown; this stub has none to give.
        await store.receive(\.photoLoaded)
        await store.send(.shareTapped)
        await store.finish()

        #expect(await sharer.shared == [
            .memory(MemoryShareData(photo: Data([2]), caption: nil, date: Self.second.createdAt, steps: 5_000,
                                    theme: Self.species.theme, scene: Self.scene(Self.second))),
            .memory(MemoryShareData(photo: Data([1]), caption: "Park", date: Self.first.createdAt, steps: nil,
                                    theme: Self.species.theme, scene: Self.scene(Self.first))),
        ])
        #expect(await health.windows == [
            Date(timeIntervalSince1970: 3 * 86_400)...Date(timeIntervalSince1970: 4 * 86_400),
        ])
        #expect(await recorder.commands.count == 2)
    }

    @Test("Share on the portrait shares the grown creature on the journey's last water and reports tank_completion_share_tapped")
    func sharePortrait() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        var state = Self.loadedState()
        state.selection = .portrait
        let store = Self.makeStore(state: state, sharer: sharer, recorder: recorder)

        await store.send(.shareTapped)
        await store.finish()

        #expect(await sharer.shared == [.creaturePortrait(Self.record, stageIndex: 2, scene: Self.portraitScene)])
        #expect(await recorder.commands == [
            .track(.init(id: .tankCompletionShareTapped, properties: [
                .tankId:         .string(Self.tankID.uuidString),
                .speciesId:      .string("goldfish"),
                .theme:          .string(Self.species.theme.analyticsName),
                .tankOrdinal:    .int(3),
                .journeyId:      .string(Self.journeyID),
                .daysToComplete: .int(6),
            ])),
        ])
    }

    @Test("Share before any of the memory's picture is read shares and reports nothing")
    func shareWithoutPictureDoesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.shareTapped)
        await store.finish()

        #expect(await recorder.commands == [])
    }

    @Test("the close button hands the sheet back to the tank")
    func closeTells() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.closeTapped)
        await store.receive(\.delegate.closed)

        #expect(await recorder.commands == [])
    }
}

// MARK: - Stubs

/// Photo files by id, in memory, recording which full-size photos were read. A missing id throws,
/// as an unreadable file does.
private actor PhotoStub: MemoryPhotoRepository {

    private let storedThumbnails: [UUID: Data]
    private let storedPhotos: [UUID: Data]
    private(set) var photoReads: [UUID] = []

    init(thumbnails: [UUID: Data] = [:], photos: [UUID: Data] = [:]) {
        self.storedThumbnails = thumbnails
        self.storedPhotos = photos
    }

    func save(_ photo: CapturedPhoto, id: UUID) async throws {
        Issue.record("The share picker never saves a memory")
    }

    func loadThumbnail(id: UUID) async throws -> Data {
        guard let data = storedThumbnails[id] else { throw MemoryPhotoError.notFound }
        return data
    }

    func loadPhoto(id: UUID) async throws -> Data {
        photoReads.append(id)
        guard let data = storedPhotos[id] else { throw MemoryPhotoError.notFound }
        return data
    }

    func remove(id: UUID) async {
        Issue.record("The share picker never removes a photo")
    }

    func sync(keeping photoIDs: Set<UUID>) async {
        Issue.record("The share picker never syncs photos")
    }
}
