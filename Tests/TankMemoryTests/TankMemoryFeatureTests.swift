#if os(iOS)
import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing
import UIKit

@testable import TankMemory

@MainActor
struct TankMemoryFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Save with a photo

    @Test("camera, Use Photo, a line and Save: the photo is written and the memory filed with it")
    func savesWithPhoto() async {
        let recorder = RecordingAnalyticsProvider()
        let repository = InMemoryMemoryPhotoRepository()
        let store = Self.makeStore(cameraAccess: .granted, repository: repository, recorder: recorder)
        let photo = CapturedPhoto(image: UIImage())

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.showsCamera = true
        }
        await store.send(.photoCaptured(photo)) {
            $0.capturedPhoto = photo
            $0.showsCamera = false
        }
        // The sheet waits for the camera to be gone.
        await store.send(.cameraDismissed) {
            $0.captionSheet = .init(id: UUID(0))
        }
        await store.send(.binding(.set(\.caption, "First walk together"))) {
            $0.caption = "First walk together"
        }
        await store.send(.saveTapped) {
            $0.isSaving = true
        }
        let memory = TankMemory(
            id: UUID(2), tankID: Self.tankID, stageIndex: 2, createdAt: Self.now,
            caption: "First walk together", photoID: UUID(1)
        )
        await store.receive(\.photoSaved.success) {
            $0.isSaving = false
            $0.captionSheet = nil
            $0.$tankMemories.withLock { $0 = [memory] }
        }
        await store.receive(\.delegate.saved)

        await store.finish()
        #expect(repository.savedIDs == [UUID(1)])
        // A first memory for the day replaces nothing, so no photo is taken back.
        #expect(repository.removedIDs == [])
        #expect(await recorder.commands == [Self.memoryAdded(hasPhoto: true, hasCaption: true, replaced: false)])
    }

    // MARK: - Caption

    @Test("a pasted newline is stripped one turn later, as the creature name's is")
    func captionLosesNewlines() async {
        let store = Self.makeStore(cameraAccess: .granted)
        await Self.openSheet(store)

        await store.send(.binding(.set(\.caption, "Rainy\nday"))) {
            $0.caption = "Rainy\nday"
        }
        await store.receive(\.enforceCaptionLimit) {
            $0.caption = "Rainyday"
        }
        await store.finish()
    }

    @Test("a caption past the cap is cut to it, counted in characters")
    func captionIsCappedInCharacters() async {
        let store = Self.makeStore(cameraAccess: .granted)
        // Flags are one Character each but several bytes and UTF-16 units.
        let long = String(repeating: "🇱🇹", count: TankMemory.captionMaxLength + 5)
        await Self.openSheet(store)

        await store.send(.binding(.set(\.caption, long))) {
            $0.caption = long
        }
        await store.receive(\.enforceCaptionLimit) {
            $0.caption = String(repeating: "🇱🇹", count: TankMemory.captionMaxLength)
        }
        await store.finish()
    }

    @Test("an empty or blank line saves the photo with no caption")
    func emptyCaptionSavesAsNone() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .granted, repository: InMemoryMemoryPhotoRepository(),
                                   recorder: recorder)
        await Self.openSheet(store)

        await store.send(.binding(.set(\.caption, "   "))) {
            $0.caption = "   "
        }
        await store.send(.saveTapped) {
            $0.isSaving = true
        }
        let memory = TankMemory(id: UUID(2), tankID: Self.tankID, stageIndex: 2, createdAt: Self.now,
                                photoID: UUID(1))
        await store.receive(\.photoSaved.success) {
            $0.isSaving = false
            $0.captionSheet = nil
            $0.$tankMemories.withLock { $0 = [memory] }
        }
        await store.receive(\.delegate.saved)

        await store.finish()
        #expect(await recorder.commands == [Self.memoryAdded(hasPhoto: true, hasCaption: false, replaced: false)])
    }

    /// A memory always has a photo: the sheet opens only on one, and Save with none, however it
    /// came about, keeps nothing (it used to file a line, or even nothing at all, as a memory).
    @Test("Save with no photo files nothing")
    func saveWithoutPhotoKeepsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .granted, repository: UnimplementedMemoryPhotoRepository(),
                                   recorder: recorder)

        await store.send(.binding(.set(\.captionSheet, .init(id: UUID(7))))) {
            $0.captionSheet = .init(id: UUID(7))
        }
        await store.send(.binding(.set(\.caption, "Just a line"))) {
            $0.caption = "Just a line"
        }
        await store.send(.saveTapped)

        await store.finish()
        #expect(store.state.tankMemories == [])
        #expect(await recorder.commands == [])
    }

    // MARK: - Replace

    @Test("a day that has a memory asks first; Replace goes on and files the new one in its place")
    func replaceConfirmed() async {
        let recorder = RecordingAnalyticsProvider()
        // Two days earlier: another day's memory, left alone.
        let earlierDay = TankMemory(id: UUID(100), tankID: Self.tankID, stageIndex: 1,
                                    createdAt: Self.now.addingTimeInterval(-2 * 86_400), caption: "Hatched",
                                    photoID: UUID(200))
        // Earlier today, at the same stage or not: today's memory.
        let sameDay = TankMemory(id: UUID(101), tankID: Self.tankID, stageIndex: 1,
                                 createdAt: Self.now.addingTimeInterval(-60), caption: "Old", photoID: UUID(201))
        let repository = InMemoryMemoryPhotoRepository()
        let store = Self.makeStore(
            memories: [earlierDay, sameDay],
            cameraAccess: .granted,
            repository: repository,
            recorder: recorder
        )
        let photo = CapturedPhoto(image: UIImage())

        await store.send(.onLoad) {
            $0.alert = TankMemoryFeature.replaceAlert
        }
        await store.send(.alert(.presented(.replace))) {
            $0.alert = nil
        }
        await store.receive(\.cameraAccessResolved) {
            $0.showsCamera = true
        }
        await store.send(.photoCaptured(photo)) {
            $0.capturedPhoto = photo
            $0.showsCamera = false
        }
        await store.send(.cameraDismissed) {
            $0.captionSheet = .init(id: UUID(0))
        }
        await store.send(.binding(.set(\.caption, "New"))) {
            $0.caption = "New"
        }
        await store.send(.saveTapped) {
            $0.isSaving = true
        }
        let memory = TankMemory(id: UUID(2), tankID: Self.tankID, stageIndex: 2, createdAt: Self.now,
                                caption: "New", photoID: UUID(1))
        await store.receive(\.photoSaved.success) {
            $0.isSaving = false
            $0.captionSheet = nil
            // In the old one's place; the other day's memory is untouched.
            $0.$tankMemories.withLock { $0 = [earlierDay, memory] }
        }
        await store.receive(\.delegate.saved)

        await store.finish()
        // The replaced memory's photo goes, here and in iCloud; the other day's stays.
        #expect(repository.removedIDs == [UUID(201)])
        #expect(await recorder.commands == [Self.memoryAdded(hasPhoto: true, hasCaption: true, replaced: true)])
    }

    @Test("Keep it ends the flow with today's memory as it was, and reports nothing")
    func replaceDeclined() async {
        let recorder = RecordingAnalyticsProvider()
        let sameDay = TankMemory(id: UUID(101), tankID: Self.tankID, stageIndex: 2,
                                 createdAt: Self.now.addingTimeInterval(-60), caption: "Old", photoID: UUID(201))
        // Unimplemented: keeping the memory must never reach the camera.
        let store = Self.makeStore(memories: [sameDay], cameraAccessService: UnimplementedCameraAccessService(),
                                   recorder: recorder)

        await store.send(.onLoad) {
            $0.alert = TankMemoryFeature.replaceAlert
        }
        await store.send(.alert(.dismiss)) {
            $0.alert = nil
        }
        await store.receive(\.delegate.cancelled)

        await store.finish()
        #expect(store.state.tankMemories == [sameDay])
        #expect(await recorder.commands == [])
    }

    @Test("this tank's memory from an earlier day, even at the same stage, asks nothing")
    func earlierDayDoesNotAsk() async {
        let yesterday = TankMemory(id: UUID(101), tankID: Self.tankID, stageIndex: 2,
                                   createdAt: Self.now.addingTimeInterval(-86_400), photoID: UUID(201))
        let store = Self.makeStore(memories: [yesterday], cameraAccess: .granted)

        // Straight to the camera: no question.
        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.showsCamera = true
        }
        await store.finish()
    }

    @Test("another tank's memory from today asks nothing")
    func otherTanksMemoryDoesNotAsk() async {
        let other = TankMemory(id: UUID(101), tankID: UUID(999), stageIndex: 2, createdAt: Self.now,
                               photoID: UUID(201))
        let store = Self.makeStore(memories: [other], cameraAccess: .granted)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.showsCamera = true
        }
        await store.finish()
    }

    // MARK: - Camera

    @Test("camera refused: an alert says it is off, every time; Not now ends the flow with nothing kept")
    func cameraDeniedExplains() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .denied, repository: UnimplementedMemoryPhotoRepository(),
                                   recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.alert = TankMemoryFeature.cameraOffAlert
        }
        await store.send(.alert(.dismiss)) {
            $0.alert = nil
        }
        await store.receive(\.delegate.cancelled)

        await store.finish()
        #expect(store.state.tankMemories == [])
        #expect(await recorder.commands == [.track(.init(id: .memoryCameraDenied, properties: Self.context))])
    }

    @Test("the camera-off alert's Open Settings opens Pixfin's page in iOS Settings and ends the flow")
    func openSettingsOpensSettings() async {
        let opened = LockIsolated<[URL]>([])
        let store = Self.makeStore(cameraAccess: .denied, openedURLs: opened)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.alert = TankMemoryFeature.cameraOffAlert
        }
        await store.send(.alert(.presented(.openSettings))) {
            $0.alert = nil
        }
        await store.receive(\.delegate.cancelled)
        await store.finish()
        #expect(opened.value == [URL(string: UIApplication.openSettingsURLString)!])
    }

    @Test("no camera on the device: the flow ends with nothing kept and nothing reported")
    func noCameraEndsFlow() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .unavailable, recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved)
        await store.receive(\.delegate.cancelled)

        await store.finish()
        #expect(store.state.captionSheet == nil)
        #expect(await recorder.commands == [])
    }

    @Test("Cancel in the camera ends the flow with nothing saved")
    func cameraCancelledEndsFlow() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .granted, repository: UnimplementedMemoryPhotoRepository(),
                                   recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.showsCamera = true
        }
        await store.send(.cameraCancelled) {
            $0.showsCamera = false
        }
        await store.send(.cameraDismissed)
        await store.receive(\.delegate.cancelled)

        await store.finish()
        #expect(store.state.tankMemories == [])
        #expect(await recorder.commands == [])
    }

    @Test("the caption sheet swiped down is a Cancel")
    func sheetSwipedDownCancels() async {
        let store = Self.makeStore(cameraAccess: .granted)
        await Self.openSheet(store)

        await store.send(.binding(.set(\.captionSheet, nil))) {
            $0.captionSheet = nil
        }
        await store.receive(\.delegate.cancelled)
        await store.finish()
        #expect(store.state.tankMemories == [])
    }

    // MARK: - Repository failure

    @Test("the photo failing to save keeps the sheet, says so, and files nothing")
    func repositoryFailureKeepsSheet() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .granted, repository: FailingMemoryPhotoRepository(),
                                   recorder: recorder)
        let photo = CapturedPhoto(image: UIImage())

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.showsCamera = true
        }
        await store.send(.photoCaptured(photo)) {
            $0.capturedPhoto = photo
            $0.showsCamera = false
        }
        await store.send(.cameraDismissed) {
            $0.captionSheet = .init(id: UUID(0))
        }
        await store.send(.saveTapped) {
            $0.isSaving = true
        }
        await store.receive(\.photoSaved.failure) {
            $0.isSaving = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(
                title: TankMemoryFeature.saveFailedTitle,
                message: TankMemoryFeature.saveFailedMessage
            )
        }

        await store.finish()
        #expect(store.state.tankMemories == [])
        #expect(await recorder.commands == [])
    }

    // MARK: - Harness

    static let tankID = UUID(500)
    static let now = Date(timeIntervalSince1970: 1_790_000_000)
    static let context: [AnalyticsParameterId: AnalyticsValue] = [
        .tankId: .string(tankID.uuidString),
        .speciesId: .string("goldfish"),
        .journeyId: .string("still-water"),
        .creatureStage: .string("juvenile"),
        .creatureStageIndex: .int(2),
    ]

    static func memoryAdded(hasPhoto: Bool, hasCaption: Bool, replaced: Bool) -> AnalyticsCommand {
        var properties = context
        properties[.hasPhoto] = .bool(hasPhoto)
        properties[.hasCaption] = .bool(hasCaption)
        properties[.replaced] = .bool(replaced)
        return .track(.init(id: .memoryAdded, properties: properties))
    }

    /// Through the camera to the caption sheet holding a photo: the flow begun, the camera
    /// granted and up, Use Photo, the camera gone.
    static func openSheet(_ store: TestStoreOf<TankMemoryFeature>) async {
        let photo = CapturedPhoto(image: UIImage())
        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.showsCamera = true
        }
        await store.send(.photoCaptured(photo)) {
            $0.capturedPhoto = photo
            $0.showsCamera = false
        }
        await store.send(.cameraDismissed) {
            $0.captionSheet = .init(id: UUID(0))
        }
    }

    static func makeStore(
        memories: [TankMemory] = [],
        cameraAccess: CameraAccess = .unavailable,
        cameraAccessService: (any CameraAccessService)? = nil,
        repository: any MemoryPhotoRepository = UnimplementedMemoryPhotoRepository(),
        openedURLs: LockIsolated<[URL]> = LockIsolated([]),
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<TankMemoryFeature> {
        TestStore(initialState: TankMemoryFeature.State(
            tankID: tankID,
            stageIndex: 2,
            creatureContext: context,
            // Value-backed: the slice is a persisted file every test would otherwise share.
            tankMemories: Shared(value: memories)
        )) {
            TankMemoryFeature()
        } withDependencies: {
            $0.uuid = .incrementing
            $0.date.now = now
            $0.cameraAccessService = cameraAccessService ?? FixedCameraAccessService(cameraAccess)
            $0.memoryPhotoRepository = repository
            $0.openURL = OpenURLEffect { url in
                openedURLs.withValue { $0.append(url) }
                return true
            }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder].compactMap { $0 })
        }
    }
}

/// Fails every write, as a full disk would.
private struct FailingMemoryPhotoRepository: MemoryPhotoRepository {
    func save(_ photo: CapturedPhoto, id: UUID) async throws { throw StubError.boom }
    func loadThumbnail(id: UUID) async throws -> Data { throw MemoryPhotoError.notFound }
    func loadPhoto(id: UUID) async throws -> Data { throw MemoryPhotoError.notFound }
    func remove(id: UUID) async { Issue.record("Nothing was filed, so nothing is replaced") }
    func sync(keeping photoIDs: Set<UUID>) async { Issue.record("Saving never syncs") }
}
#endif
