import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Testing

@testable import Gallery

/// The Gallery's two segments and its memories: the segmented control, the Memories segment
/// (`MemoryAlbum`, lazy thumbnails, the viewer), and an archived creature's entry showing its
/// own tank's memories.
///
/// Every persisted slice the Gallery reads (`gallerySegment`, `tankMemories`, `currentTank`) is
/// value-backed per test with `Shared(value:)`, since the persisted keys are shared by every
/// test in the process.
@MainActor
struct GalleryMemoriesTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Fixtures

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
    private static let betta = BundledSpeciesRepository().species(id: "betta")!

    private static let runningTankID = UUID(uuidString: "AAAA0000-0000-0000-0000-000000000001")!
    private static let olderTankID = UUID(uuidString: "AAAA0000-0000-0000-0000-000000000002")!
    private static let newerTankID = UUID(uuidString: "AAAA0000-0000-0000-0000-000000000003")!
    private static let barrenTankID = UUID(uuidString: "AAAA0000-0000-0000-0000-000000000004")!

    private static func record(
        tankID: UUID, name: String, species: Species, completedDay: Int, variantID: String? = nil
    ) -> GalleryRecord {
        GalleryRecord(
            id: UUID(),
            tankID: tankID,
            tankOrdinal: completedDay,
            creatureName: name,
            species: species,
            theme: species.theme,
            startedAt: Date(timeIntervalSince1970: TimeInterval(completedDay - 1) * 86_400),
            completedAt: Date(timeIntervalSince1970: TimeInterval(completedDay) * 86_400),
            daysToComplete: 1,
            totalSteps: 40_000,
            seed: 0,
            variantID: variantID
        )
    }

    private static let olderRecord = record(tankID: olderTankID, name: "Finn", species: goldfish, completedDay: 10)
    private static let newerRecord = record(tankID: newerTankID, name: "Siam", species: betta, completedDay: 20)
    private static let barrenRecord = record(tankID: barrenTankID, name: "Quiet", species: goldfish, completedDay: 30)

    private static func runningTank(name: String = "Bubbles", completedAt: Date? = nil) -> Tank {
        Tank(
            id: runningTankID,
            startedAt: Date(timeIntervalSince1970: 40 * 86_400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 4,
            companionSpecies: goldfish,
            companionName: name,
            completedAt: completedAt
        )
    }

    private static func memory(
        _ id: Int, tank: UUID, stage: Int, caption: String? = nil, photo: Int
    ) -> TankMemory {
        // A day per stage, so the order kept is the stage order these tests read.
        TankMemory(
            id: UUID(id), tankID: tank, stageIndex: stage,
            createdAt: Date(timeIntervalSince1970: TimeInterval(stage) * 86_400 + TimeInterval(id) * 60),
            caption: caption, photoID: UUID(photo)
        )
    }

    /// Listed out of order: the surfaces sort them by when they were kept.
    private static let memories: [TankMemory] = [
        memory(1, tank: olderTankID, stage: 2, caption: "Grown", photo: 101),
        memory(2, tank: olderTankID, stage: 0, photo: 100),
        memory(3, tank: newerTankID, stage: 1, caption: "Rainy day", photo: 300),
        memory(4, tank: runningTankID, stage: 0, caption: "First walk", photo: 400),
        // A memory whose tank is neither running nor archived: nothing to name it by.
        memory(5, tank: UUID(uuidString: "AAAA0000-0000-0000-0000-0000000000FF")!, stage: 0, caption: "Orphan", photo: 500),
    ]

    private static func state(
        segment: GallerySegment = .collection,
        memories: [TankMemory] = memories,
        currentTank: Tank? = runningTank(),
        lifetimeSteps: Int = 0,
        records: [GalleryRecord] = [olderRecord, newerRecord, barrenRecord]
    ) -> GalleryListFeature.State {
        var state = GalleryListFeature.State()
        state.$currentLifetimeSteps = Shared(value: lifetimeSteps)
        state.$rememberedSegment = Shared(value: segment)
        state.$tankMemories = Shared(value: memories)
        state.$currentTank = Shared(value: currentTank)
        state.$entitlement = Shared(value: .notSubscribed)
        state.records = records
        state.catalog = BundledSpeciesRepository().allSpecies()
        return state
    }

    private static func makeStore(
        _ initial: GalleryListFeature.State,
        photos: StubMemoryPhotoRepository = StubMemoryPhotoRepository(),
        recorder: RecordingAnalyticsProvider
    ) -> TestStoreOf<GalleryListFeature> {
        TestStore(initialState: initial) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.memoryPhotoRepository = photos
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
    }

    // MARK: - Grouping

    @Test("the album lists the running tank first, then archived tanks newest first, each in the order kept")
    func albumOrdering() {
        let album = Self.state().memoryAlbum
        #expect(album.map(\.id) == [Self.runningTankID, Self.newerTankID, Self.olderTankID])
        #expect(album[0].isRunning)
        #expect(album[0].name == "Bubbles")
        #expect(album[1].name == "Siam")
        // The order kept within a tank, whatever order the slice lists them in.
        #expect(album[2].memories.map(\.stageIndex) == [0, 2])
    }

    @Test("a tank without memories, and a memory without a known tank, are left out")
    func albumLeavesOutEmptyTanksAndOrphans() {
        let album = Self.state().memoryAlbum
        #expect(!album.contains { $0.id == Self.barrenTankID })
        #expect(!album.flatMap(\.memories).contains { $0.caption == "Orphan" })
        #expect(album.flatMap(\.memories).count == 4)
    }

    @Test("a running tank with no memories has no group; the archived ones still list")
    func runningTankWithoutMemoriesIsLeftOut() {
        let album = Self.state(memories: Self.memories.filter { $0.tankID != Self.runningTankID }).memoryAlbum
        #expect(album.map(\.id) == [Self.newerTankID, Self.olderTankID])
    }

    @Test("a completed tank already archived lists once, under its record's frozen name, among the archived")
    func completedCurrentTankListsOnceAsArchived() {
        let completedDay = Date(timeIntervalSince1970: 50 * 86_400)
        let archived = Self.record(tankID: Self.runningTankID, name: "Bubbles", species: Self.goldfish, completedDay: 50)
        let album = Self.state(
            // Renamed after archival would be impossible; a different live name proves which one is read.
            currentTank: Self.runningTank(name: "Live name", completedAt: completedDay),
            records: [Self.olderRecord, Self.newerRecord, archived]
        ).memoryAlbum
        #expect(album.map(\.id) == [Self.runningTankID, Self.newerTankID, Self.olderTankID])
        #expect(album[0].isRunning == false)
        #expect(album[0].name == "Bubbles")
    }

    // MARK: - Steps a day

    @Test("an archived tank averages its steps over the days it took")
    func archivedAverage() {
        let group = Self.group(completedAt: Date(timeIntervalSince1970: 10 * 86_400), days: 10, steps: 62_140)
        #expect(group.day(now: .distantFuture) == 10)
        #expect(group.averageStepsPerDay(now: .distantFuture) == 6_214)
    }

    @Test("the running tank averages its steps so far over its days so far")
    func runningAverage() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Vilnius")!
        let started = calendar.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: 19))!
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 9))!
        let group = Self.group(startedAt: started, completedAt: nil, days: 0, steps: 17_400)
        // Day 3: the 22nd, 23rd and 24th.
        #expect(group.day(now: now, calendar: calendar) == 3)
        #expect(group.averageStepsPerDay(now: now, calendar: calendar) == 5_800)
    }

    @Test("no steps to tell is no average, never 0 steps a day")
    func noStepsNoAverage() {
        #expect(Self.group(completedAt: nil, days: 0, steps: 0).averageStepsPerDay(now: Date()) == nil)
    }

    @Test("the running tank's steps are the lifetime count less its start snapshot")
    func runningTankStepsFromLifetime() {
        let album = Self.state(lifetimeSteps: 9_000).memoryAlbum
        #expect(album.first?.isRunning == true)
        #expect(album.first?.steps == 9_000)
        // Archived tanks keep their frozen totals.
        #expect(album.dropFirst().allSatisfy { $0.steps == 40_000 })
    }

    private static func group(
        startedAt: Date = Date(timeIntervalSince1970: 0), completedAt: Date?, days: Int, steps: Int
    ) -> MemoryTankGroup {
        MemoryTankGroup(
            id: UUID(), species: goldfish, variantID: nil, name: "Finn", journeyID: "",
            startedAt: startedAt, completedAt: completedAt, days: days, steps: steps,
            memories: [memory(1, tank: olderTankID, stage: 0, photo: 101)]
        )
    }

    @Test("no memories at all is an empty album, which draws the one-line pointer at the camera")
    func noMemoriesIsEmpty() {
        #expect(Self.state(memories: []).memoryAlbum.isEmpty)
    }

    // MARK: - Segments

    @Test("switching segments remembers the choice and reports it with the screen it reveals")
    func segmentSwitchPersistsAndReports() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = Self.state()
        let remembered = initial.$rememberedSegment
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.segmentSelected(.memories)) {
            $0.$rememberedSegment.withLock { $0 = .memories }
        }
        #expect(remembered.wrappedValue == .memories)

        await store.send(.segmentSelected(.collection)) {
            $0.$rememberedSegment.withLock { $0 = .collection }
        }
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(id: .gallerySegmentSelected, properties: [.segment: .string("memories")])),
            .screen(.galleryMemories),
            .track(.init(id: .gallerySegmentSelected, properties: [.segment: .string("collection")])),
            // Back on the grid: its screen and its view event, as any reveal of it reports.
            .screen(.gallery),
            .track(.init(id: .galleryViewed, properties: [
                .recordsCount:     .int(3),
                .speciesCollected: .int(2),
                .isPremium:        .bool(false),
            ])),
        ])
    }

    @Test("selecting the segment already showing changes and reports nothing")
    func reselectingIsSilent() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.state(segment: .memories), recorder: recorder)
        await store.send(.segmentSelected(.memories))
        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("a tab opening on the remembered Memories segment announces its screen, and no segment event or grid view")
    func onLoadRestoresMemoriesSilently() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.state(segment: .memories, records: [])) {
            GalleryListFeature()
        } withDependencies: {
            $0.galleryRepository = FixedGalleryRepository(records: [Self.olderRecord])
            $0.galleryStatsRepository = MockGalleryStatsRepository()
            $0.speciesRepository = BundledSpeciesRepository()
            $0.memoryPhotoRepository = StubMemoryPhotoRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.receive(\.loadResolved)
        await store.finish()

        #expect(store.state.segment == .memories)
        #expect(await recorder.commands == [.screen(.galleryMemories)])
    }

    // MARK: - Lazy thumbnails

    @Test("a tank's group coming on screen reads its thumbnails in the order kept, once")
    func tankAppearingLoadsItsThumbnails() async {
        let recorder = RecordingAnalyticsProvider()
        let photos = StubMemoryPhotoRepository(thumbnails: [
            UUID(100): Data([1]), UUID(101): Data([2]), UUID(400): Data([4]),
        ])
        let store = Self.makeStore(Self.state(segment: .memories), photos: photos, recorder: recorder)

        // Only the older tank's: the running tank's photo waits for its own group.
        await store.send(.memoryTankAppeared(Self.olderTankID)) {
            $0.requestedThumbnails = [UUID(100), UUID(101)]
        }
        await store.receive(\.thumbnailLoaded) {
            $0.thumbnails[UUID(100)] = Data([1])
        }
        await store.receive(\.thumbnailLoaded) {
            $0.thumbnails[UUID(101)] = Data([2])
        }

        // Back on screen: nothing left to read.
        await store.send(.memoryTankAppeared(Self.olderTankID))

        await store.finish()
        #expect(await photos.thumbnailReads == [UUID(100), UUID(101)])
        #expect(await recorder.commands == [])
    }

    @Test("a thumbnail that cannot be read leaves the card's placeholder and is not read again")
    func failedThumbnailKeepsPlaceholder() async {
        let recorder = RecordingAnalyticsProvider()
        // Nothing stored under 400.
        let photos = StubMemoryPhotoRepository()
        let store = Self.makeStore(Self.state(segment: .memories), photos: photos, recorder: recorder)

        await store.send(.memoryTankAppeared(Self.runningTankID)) {
            $0.requestedThumbnails = [UUID(400)]
        }
        await store.receive(\.thumbnailLoaded)
        await store.send(.memoryTankAppeared(Self.runningTankID))
        await store.finish()

        #expect(store.state.thumbnails.isEmpty)
        #expect(await photos.thumbnailReads == [UUID(400)])
    }

    // MARK: - Viewer

    @Test("a card opens the viewer on its memory, reads its photo and reports memory_viewed; a swipe stays in its tank")
    func cardOpensViewerFromTheMemoriesSegment() async {
        let recorder = RecordingAnalyticsProvider()
        let photos = StubMemoryPhotoRepository(photos: [UUID(100): Data([10]), UUID(101): Data([11])])
        let store = Self.makeStore(Self.state(segment: .memories), photos: photos, recorder: recorder)
        let first = Self.memories[1]   // older tank, stage 0
        let second = Self.memories[0]  // older tank, stage 2

        await store.send(.memoryTapped(first.id)) {
            $0.memoryViewer = .init(id: first.id, tankID: Self.olderTankID)
            $0.viewedMemoryID = first.id
        }
        await store.receive(\.photoLoaded) {
            $0.photos[UUID(100)] = Data([10])
        }
        // The viewer's pages are its tank's memories, in the order kept.
        #expect(store.state.viewedGroup?.memories.map(\.id) == [first.id, second.id])

        await store.send(.binding(.set(\.viewedMemoryID, second.id))) {
            $0.viewedMemoryID = second.id
        }
        await store.receive(\.photoLoaded) {
            $0.photos[UUID(101)] = Data([11])
        }

        await store.send(.memoryViewerCloseTapped) {
            $0.memoryViewer = nil
            $0.viewedMemoryID = nil
        }
        await store.finish()

        // The tap only; the swipe and the close report nothing. Never the caption.
        #expect(await recorder.commands == [
            .track(.init(id: .memoryViewed, properties: [
                .hasCaption:         .bool(false),
                .source:             .string("gallery"),
                .tankId:             .string(Self.olderTankID.uuidString),
                .speciesId:          .string("goldfish"),
                .journeyId:          .string(Self.olderRecord.journeyID),
                .creatureStage:      .string(Self.goldfish.growthStages[0].id),
                .creatureStageIndex: .int(0),
            ])),
        ])
    }

    @Test("a photo that cannot be read stops the viewer waiting for it")
    func unreadablePhotoIsMarked() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.state(segment: .memories), recorder: recorder)
        let memory = Self.memories[3]  // running tank, photo 400, nothing stored

        await store.send(.memoryTapped(memory.id)) {
            $0.memoryViewer = .init(id: memory.id, tankID: Self.runningTankID)
            $0.viewedMemoryID = memory.id
        }
        await store.receive(\.photoLoaded) {
            $0.unreadablePhotos = [UUID(400)]
        }
        // Shown again: not asked for again.
        await store.send(.binding(.set(\.viewedMemoryID, memory.id)))
        await store.finish()
        #expect(await recorder.commands.count == 1)
    }

    /// Only iCloud has the full-size photo and the device is offline: the page keeps the
    /// thumbnail and says so, and the next time the photo is shown it is asked for again.
    @Test("a full-size photo out of reach in iCloud is marked offline, and read once it can be")
    func offlinePhotoIsAskedForAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let photos = StubMemoryPhotoRepository(photos: [UUID(400): Data([40])], onlyInCloud: [UUID(400)])
        let store = Self.makeStore(Self.state(segment: .memories), photos: photos, recorder: recorder)
        let memory = Self.memories[3]  // running tank, photo 400

        await store.send(.memoryTapped(memory.id)) {
            $0.memoryViewer = .init(id: memory.id, tankID: Self.runningTankID)
            $0.viewedMemoryID = memory.id
        }
        await store.receive(\.photoLoaded) {
            $0.offlinePhotos = [UUID(400)]
        }
        await photos.goOnline()
        // Shown again: asked for again, and this time read.
        await store.send(.binding(.set(\.viewedMemoryID, memory.id)))
        await store.receive(\.photoLoaded) {
            $0.offlinePhotos = []
            $0.photos[UUID(400)] = Data([40])
        }
        await store.finish()
        #expect(await recorder.commands.count == 1)
    }

    @Test("a tap on a memory with no tank to show it under, or none at all, opens and reports nothing")
    func unknownMemoryOpensNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.state(segment: .memories), recorder: recorder)
        await store.send(.memoryTapped(Self.memories[4].id))
        await store.send(.memoryTapped(UUID(999)))
        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - Share

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    @Test("Share in the Memories segment's viewer shares the memory under the day's steps and reports memory_share_tapped")
    func shareFromTheMemoriesSegment() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let store = Self.makeStore(Self.state(segment: .memories), recorder: recorder)
        store.dependencies.sharingService = sharer
        store.dependencies.healthKitService = DayStepsHealthKitService(steps: 6_120)
        store.dependencies.journeyRepository = BundledJourneyRepository()
        store.dependencies.calendar = Self.utcCalendar
        let memory = Self.memories[0]  // older tank (goldfish "Finn"), stage 2, "Grown", photo 101

        // The thumbnail the segment read stands in for the full size.
        await store.send(.thumbnailLoaded(photoID: UUID(101), .success(Data([5])))) {
            $0.thumbnails[UUID(101)] = Data([5])
        }
        await store.send(.memoryShareTapped(memory.id))
        // A memory with no tank to name it by, and one never kept, share nothing.
        await store.send(.memoryShareTapped(Self.memories[4].id))
        await store.send(.memoryShareTapped(UUID(999)))
        await store.finish()

        #expect(await sharer.shared == [.memory(MemoryShareData(
            photo: Data([5]),
            caption: "Grown",
            date: memory.createdAt,
            steps: 6_120,
            theme: Self.goldfish.theme,
            scene: BundledJourneyRepository().scene(
                journeyID: Self.olderRecord.journeyID,
                theme: Self.goldfish.theme,
                progress: MemoryShareData.journeyProgress(species: Self.goldfish, stageIndex: 2)
            )
        ))])
        #expect(await recorder.commands == [
            .track(.memoryShareTapped(memory, species: Self.goldfish, journeyID: Self.olderRecord.journeyID,
                                      source: .gallery)),
        ])
    }

    @Test("Share before any of a photo is read shares and reports nothing")
    func shareWithoutPictureDoesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.state(segment: .memories), recorder: recorder)
        store.dependencies.sharingService = UnimplementedSharingService()
        await store.send(.memoryShareTapped(Self.memories[1].id))  // photo 100, never read
        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - Navigation stack

    @Test("the tab's current screen is the root's segment")
    func currentScreenFollowsTheSegment() {
        var stack = GalleryListNavigationStackFeature.State()
        stack.gallery = Self.state(segment: .memories)
        #expect(stack.currentScreen == .galleryMemories)
        stack.gallery = Self.state(segment: .collection)
        #expect(stack.currentScreen == .gallery)
    }

    @Test("a roster row opens the archived creature's entry with its own tank's memories, in the order kept")
    func entryIsHandedItsTanksMemories() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.gallery = Self.state()
        initial.path.append(.speciesRoster(SpeciesRosterFeature.State(
            species: Self.goldfish,
            records: [Self.olderRecord]
        )))
        let store = TestStore(initialState: initial) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let id = store.state.path.ids[0]
        await store.send(.path(.element(id: id, action: .speciesRoster(.delegate(.openEntry(Self.olderRecord)))))) {
            $0.path.append(.entryDetails(GalleryEntryFeature.State(
                record: Self.olderRecord,
                memories: [Self.memories[1], Self.memories[0]]
            )))
        }
    }

    @Test("popping back to a root on the Memories segment announces its screen and no grid view")
    func popToMemoriesRootAnnouncesItsScreen() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = GalleryListNavigationStackFeature.State()
        initial.gallery = Self.state(segment: .memories)
        initial.path.append(.entryDetails(GalleryEntryFeature.State(record: Self.olderRecord)))
        let store = TestStore(initialState: initial) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.path(.popFrom(id: store.state.path.ids[0])))
        await store.finish()
        #expect(await recorder.commands == [.screen(.galleryMemories)])
    }

    // MARK: - Gallery entry

    @Test("an entry keeps only its own tank's memories, in the order kept")
    func entryMatchesMemoriesByTankID() {
        let state = GalleryEntryFeature.State(record: Self.olderRecord, memories: Self.memories)
        #expect(state.memories.map(\.id) == [Self.memories[1].id, Self.memories[0].id])
        #expect(GalleryEntryFeature.State(record: Self.barrenRecord, memories: Self.memories).memories.isEmpty)
    }

    @Test("an entry reads its memories' thumbnails on load; one that cannot be read keeps its placeholder")
    func entryLoadsThumbnails() async {
        let photos = StubMemoryPhotoRepository(thumbnails: [UUID(101): Data([2])])
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.olderRecord, memories: Self.memories)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.memoryPhotoRepository = photos
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.onLoad)
        // The order kept: 100 first, which is missing and changes nothing.
        await store.receive(\.thumbnailLoaded)
        await store.receive(\.thumbnailLoaded) {
            $0.thumbnails[UUID(101)] = Data([2])
        }
        await store.finish()
        #expect(await photos.thumbnailReads == [UUID(100), UUID(101)])
    }

    @Test("an entry's full-size photo out of reach in iCloud is marked offline, and read once it can be")
    func entryOfflinePhotoIsAskedForAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let photos = StubMemoryPhotoRepository(photos: [UUID(101): Data([11])], onlyInCloud: [UUID(101)])
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.olderRecord, memories: Self.memories)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.memoryPhotoRepository = photos
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let memory = Self.memories[0]  // photo 101

        await store.send(.memoryTapped(memory.id)) {
            $0.memoryViewer = .init(id: memory.id)
            $0.viewedMemoryID = memory.id
        }
        await store.receive(\.photoLoaded) {
            $0.offlinePhotos = [UUID(101)]
        }
        await photos.goOnline()
        await store.send(.binding(.set(\.viewedMemoryID, memory.id)))
        await store.receive(\.photoLoaded) {
            $0.offlinePhotos = []
            $0.photos[UUID(101)] = Data([11])
        }
        await store.finish()
        #expect(await recorder.commands.count == 1)
    }

    @Test("an entry's card opens the viewer and reports memory_viewed from the entry")
    func entryCardOpensViewer() async {
        let recorder = RecordingAnalyticsProvider()
        let photos = StubMemoryPhotoRepository(photos: [UUID(101): Data([11])])
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.olderRecord, memories: Self.memories)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.memoryPhotoRepository = photos
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let memory = Self.memories[0]  // stage 2, "Grown", photo 101

        await store.send(.memoryTapped(memory.id)) {
            $0.memoryViewer = .init(id: memory.id)
            $0.viewedMemoryID = memory.id
        }
        await store.receive(\.photoLoaded) {
            $0.photos[UUID(101)] = Data([11])
        }
        await store.send(.memoryViewerCloseTapped) {
            $0.memoryViewer = nil
            $0.viewedMemoryID = nil
        }
        // A memory of another tank is not this entry's to open.
        await store.send(.memoryTapped(Self.memories[3].id))
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(id: .memoryViewed, properties: [
                .hasCaption:         .bool(true),
                .source:             .string("gallery_entry"),
                .tankId:             .string(Self.olderTankID.uuidString),
                .speciesId:          .string("goldfish"),
                .journeyId:          .string(Self.olderRecord.journeyID),
                .creatureStage:      .string(Self.goldfish.growthStages[2].id),
                .creatureStageIndex: .int(2),
            ])),
        ])
    }

    @Test("Share in an entry's viewer shares the read photo under the day's steps and reports from the entry")
    func entryShare() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.olderRecord, memories: Self.memories)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.memoryPhotoRepository = StubMemoryPhotoRepository()
            $0.sharingService = sharer
            $0.healthKitService = DayStepsHealthKitService(steps: 9_030)
            $0.journeyRepository = BundledJourneyRepository()
            $0.calendar = Self.utcCalendar
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let memory = Self.memories[0]  // stage 2, "Grown", photo 101

        // Nothing of its photo read yet: nothing to share.
        await store.send(.memoryShareTapped(memory.id))
        await store.send(.photoLoaded(photoID: UUID(101), .success(Data([11])))) {
            $0.photos[UUID(101)] = Data([11])
        }
        await store.send(.memoryShareTapped(memory.id))
        // A memory of another tank is not this entry's to share.
        await store.send(.memoryShareTapped(Self.memories[3].id))
        await store.finish()

        #expect(await sharer.shared == [.memory(MemoryShareData(
            photo: Data([11]),
            caption: "Grown",
            date: memory.createdAt,
            steps: 9_030,
            theme: Self.olderRecord.theme,
            scene: BundledJourneyRepository().scene(
                journeyID: Self.olderRecord.journeyID,
                theme: Self.olderRecord.theme,
                progress: MemoryShareData.journeyProgress(species: Self.goldfish, stageIndex: 2)
            )
        ))])
        #expect(await recorder.commands == [
            .track(.memoryShareTapped(memory, species: Self.goldfish, journeyID: Self.olderRecord.journeyID,
                                      source: .galleryEntry)),
        ])
    }
}

// MARK: - Stubs

/// Photo files by id, in memory, recording which thumbnails were read and in what order. A
/// missing id throws, as an unreadable file does. The full-size photos in `onlyInCloud` throw
/// `needsConnection` until `goOnline()`, as photos only iCloud holds do on a device offline.
actor StubMemoryPhotoRepository: MemoryPhotoRepository {

    private let storedThumbnails: [UUID: Data]
    private let storedPhotos: [UUID: Data]
    private var onlyInCloud: Set<UUID>
    private(set) var thumbnailReads: [UUID] = []

    init(thumbnails: [UUID: Data] = [:], photos: [UUID: Data] = [:], onlyInCloud: Set<UUID> = []) {
        self.storedThumbnails = thumbnails
        self.storedPhotos = photos
        self.onlyInCloud = onlyInCloud
    }

    func goOnline() {
        onlyInCloud = []
    }

    func save(_ photo: CapturedPhoto, id: UUID) async throws {
        Issue.record("The Gallery never saves a memory")
    }

    func loadThumbnail(id: UUID) async throws -> Data {
        thumbnailReads.append(id)
        guard let data = storedThumbnails[id] else { throw MemoryPhotoError.notFound }
        return data
    }

    func loadPhoto(id: UUID) async throws -> Data {
        if onlyInCloud.contains(id) { throw MemoryPhotoError.needsConnection }
        guard let data = storedPhotos[id] else { throw MemoryPhotoError.notFound }
        return data
    }

    func remove(id: UUID) async {
        Issue.record("The Gallery never removes a photo")
    }

    func sync(keeping photoIDs: Set<UUID>) async {
        Issue.record("The Gallery never syncs photos")
    }
}

private struct FixedGalleryRepository: GalleryRepository {
    let stored: [GalleryRecord]
    init(records: [GalleryRecord]) { self.stored = records }
    func records() async -> [GalleryRecord] { stored }
}
