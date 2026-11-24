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
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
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
        #expect(await recorder.commands == [Self.memoryAdded(hasPhoto: true, hasCaption: true, replaced: false)])
    }

    // MARK: - Caption only

    @Test("no camera: the sheet opens with no photo and no note, and saves the line alone")
    func savesCaptionOnlyWithoutCamera() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .unavailable, recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
        }
        // A pasted newline is stripped one turn later, as the creature name's is.
        await store.send(.binding(.set(\.caption, "Rainy\nday"))) {
            $0.caption = "Rainy\nday"
        }
        await store.receive(\.enforceCaptionLimit) {
            $0.caption = "Rainyday"
        }
        let memory = TankMemory(
            id: UUID(1), tankID: Self.tankID, stageIndex: 2, createdAt: Self.now,
            caption: "Rainyday", photoID: nil
        )
        await store.send(.saveTapped) {
            $0.captionSheet = nil
            $0.$tankMemories.withLock { $0 = [memory] }
        }
        await store.receive(\.delegate.saved)

        await store.finish()
        #expect(await recorder.commands == [Self.memoryAdded(hasPhoto: false, hasCaption: true, replaced: false)])
    }

    @Test("a caption past the cap is cut to it, counted in characters")
    func captionIsCappedInCharacters() async {
        let store = Self.makeStore(cameraAccess: .unavailable)
        // Flags are one Character each but several bytes and UTF-16 units.
        let long = String(repeating: "🇱🇹", count: TankMemory.captionMaxLength + 5)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
        }
        await store.send(.binding(.set(\.caption, long))) {
            $0.caption = long
        }
        await store.receive(\.enforceCaptionLimit) {
            $0.caption = String(repeating: "🇱🇹", count: TankMemory.captionMaxLength)
        }
        await store.finish()
    }

    @Test("an empty or blank line saves as no caption")
    func emptyCaptionSavesAsNone() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .unavailable, recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
        }
        await store.send(.binding(.set(\.caption, "   "))) {
            $0.caption = "   "
        }
        let memory = TankMemory(id: UUID(1), tankID: Self.tankID, stageIndex: 2, createdAt: Self.now)
        await store.send(.saveTapped) {
            $0.captionSheet = nil
            $0.$tankMemories.withLock { $0 = [memory] }
        }
        await store.receive(\.delegate.saved)

        await store.finish()
        #expect(await recorder.commands == [Self.memoryAdded(hasPhoto: false, hasCaption: false, replaced: false)])
    }

    // MARK: - Replace

    @Test("a stage that has a memory asks first; Replace goes on and files the new one in its place")
    func replaceConfirmed() async {
        let recorder = RecordingAnalyticsProvider()
        let earlierStage = TankMemory(id: UUID(100), tankID: Self.tankID, stageIndex: 1, createdAt: Self.now, caption: "Hatched")
        let sameStage = TankMemory(id: UUID(101), tankID: Self.tankID, stageIndex: 2, createdAt: Self.now, caption: "Old")
        let store = Self.makeStore(
            memories: [earlierStage, sameStage],
            cameraAccess: .unavailable,
            recorder: recorder
        )

        await store.send(.onLoad) {
            $0.alert = TankMemoryFeature.replaceAlert
        }
        await store.send(.alert(.presented(.replace))) {
            $0.alert = nil
        }
        await store.receive(\.cameraAccessResolved) {
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
        }
        await store.send(.binding(.set(\.caption, "New"))) {
            $0.caption = "New"
        }
        let memory = TankMemory(id: UUID(1), tankID: Self.tankID, stageIndex: 2, createdAt: Self.now, caption: "New")
        await store.send(.saveTapped) {
            $0.captionSheet = nil
            // In the old one's place; the other stage's memory is untouched.
            $0.$tankMemories.withLock { $0 = [earlierStage, memory] }
        }
        await store.receive(\.delegate.saved)

        await store.finish()
        #expect(await recorder.commands == [Self.memoryAdded(hasPhoto: false, hasCaption: true, replaced: true)])
    }

    @Test("Keep it ends the flow with the stage's memory as it was, and reports nothing")
    func replaceDeclined() async {
        let recorder = RecordingAnalyticsProvider()
        let sameStage = TankMemory(id: UUID(101), tankID: Self.tankID, stageIndex: 2, createdAt: Self.now, caption: "Old")
        // Unimplemented: keeping the memory must never reach the camera.
        let store = Self.makeStore(memories: [sameStage], cameraAccessService: UnimplementedCameraAccessService(),
                                   recorder: recorder)

        await store.send(.onLoad) {
            $0.alert = TankMemoryFeature.replaceAlert
        }
        await store.send(.alert(.dismiss)) {
            $0.alert = nil
        }
        await store.receive(\.delegate.cancelled)

        await store.finish()
        #expect(store.state.tankMemories == [sameStage])
        #expect(await recorder.commands == [])
    }

    @Test("another tank's memory for the same stage index asks nothing")
    func otherTanksMemoryDoesNotAsk() async {
        let other = TankMemory(id: UUID(101), tankID: UUID(999), stageIndex: 2, createdAt: Self.now)
        let store = Self.makeStore(memories: [other], cameraAccess: .unavailable)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
        }
        await store.send(.cancelTapped) {
            $0.captionSheet = nil
        }
        await store.receive(\.delegate.cancelled)
        await store.finish()
    }

    // MARK: - Camera

    @Test("camera refused: the sheet opens with no photo and says where to turn it on, once")
    func cameraDeniedShowsNoteOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .denied, cameraNoteShown: false, recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.$cameraNoteShown.withLock { $0 = true }
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: true)
        }
        await store.send(.cancelTapped) {
            $0.captionSheet = nil
        }
        await store.receive(\.delegate.cancelled)

        await store.finish()
        #expect(await recorder.commands == [.track(.init(id: .memoryCameraDenied, properties: Self.context))])
    }

    @Test("camera refused again: no note the second time, still reported")
    func cameraDeniedAgainSaysNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(cameraAccess: .denied, cameraNoteShown: true, recorder: recorder)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
        }
        await store.finish()
        #expect(await recorder.commands == [.track(.init(id: .memoryCameraDenied, properties: Self.context))])
    }

    @Test("the note's Open Settings opens Pixfin's page in iOS Settings")
    func openSettingsOpensSettings() async {
        let opened = LockIsolated<[URL]>([])
        let store = Self.makeStore(cameraAccess: .denied, cameraNoteShown: false, openedURLs: opened)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.$cameraNoteShown.withLock { $0 = true }
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: true)
        }
        await store.send(.openSettingsTapped)
        await store.finish()
        #expect(opened.value == [URL(string: UIApplication.openSettingsURLString)!])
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
        let store = Self.makeStore(cameraAccess: .unavailable)

        await store.send(.onLoad)
        await store.receive(\.cameraAccessResolved) {
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
        }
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
            $0.captionSheet = .init(id: UUID(0), showsCameraNote: false)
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

    static func makeStore(
        memories: [TankMemory] = [],
        cameraAccess: CameraAccess = .unavailable,
        cameraAccessService: (any CameraAccessService)? = nil,
        repository: any MemoryPhotoRepository = UnimplementedMemoryPhotoRepository(),
        // Value-backed: a persisted app-storage key, which a run of another test would leave set.
        cameraNoteShown: Bool = true,
        openedURLs: LockIsolated<[URL]> = LockIsolated([]),
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<TankMemoryFeature> {
        TestStore(initialState: TankMemoryFeature.State(
            tankID: tankID,
            stageIndex: 2,
            creatureContext: context,
            // Value-backed: the slice is a persisted file every test would otherwise share.
            tankMemories: Shared(value: memories),
            cameraNoteShown: Shared(value: cameraNoteShown)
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
}
#endif
