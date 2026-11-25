import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// One memory for the running tank's day: a photo from the system camera and an optional line.
/// **A memory always has a photo** (2026-11-24): the line is the photo's caption, never a memory
/// of its own.
///
/// The flow, once the tank presents it:
/// 1. **Replace?** When the tank already kept a memory today, a plain alert asks first (Replace /
///    Keep it). Keeping it ends the flow with nothing changed.
/// 2. **Camera.** Access is asked for (the system prompt only while it has never been
///    answered). Granted, the system camera comes up full screen, with its own shutter, Retake
///    and Use Photo; cancelling it ends the flow. Refused, a plain alert says camera access is
///    off and offers Open Settings or Not now; either ends the flow with nothing kept, every
///    time, since without the camera there is nothing else to do. No camera at all (only the
///    simulator; a DEBUG build there gets a stand-in camera instead), the flow ends.
/// 3. **Caption.** A sheet with the photo and one optional line: Save files the memory
///    (`tankMemories`), replacing today's earlier one if the reader agreed to; Cancel
///    leaves everything as it was.
///
/// The flow is started only on a running tank (the tank shows its button nowhere else), and
/// one already open when the tank completes still finishes: it was begun while the tank ran.
/// After that the tank's memories are frozen. Nothing here, or anywhere, deletes a memory.
///
/// Talks to the tank only through `delegate`: `.saved` or `.cancelled`, after which the tank
/// takes the flow down.
@Reducer
public struct TankMemoryFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        let tankID: Tank.ID
        /// The creature's stage when the flow began, recorded on the memory (which is keyed by
        /// its day, not its stage).
        let stageIndex: Int
        /// The tank's shared creature context, for this flow's events.
        let creatureContext: [AnalyticsParameterId: AnalyticsValue]
        @Shared var tankMemories: [TankMemory]
        /// The replace question, or that camera access is off, while it is up.
        @Presents var alert: AlertState<Action.Alert>?
        /// Whether the system camera is up.
        var showsCamera: Bool
        /// The photo the camera handed back with Use Photo, kept until the memory is saved.
        var capturedPhoto: CapturedPhoto?
        /// The caption sheet, while it is up.
        var captionSheet: CaptionSheet?
        var caption: String
        /// Whether the photo's files are being written.
        var isSaving: Bool
        var errorAlert: ErrorAlert.State

        public init(
            tankID: Tank.ID,
            stageIndex: Int,
            creatureContext: [AnalyticsParameterId: AnalyticsValue] = [:],
            tankMemories: Shared<[TankMemory]> = Shared(wrappedValue: [], .tankMemories)
        ) {
            self.tankID = tankID
            self.stageIndex = stageIndex
            self.creatureContext = creatureContext
            self._tankMemories = tankMemories
            self.alert = nil
            self.showsCamera = false
            self.capturedPhoto = nil
            self.captionSheet = nil
            self.caption = ""
            self.isSaving = false
            self.errorAlert = ErrorAlert.State()
        }

        /// Whether the system camera is up, full screen over the tank: the tank's soundscape goes
        /// quiet under it as it does under the paywall.
        public var isCameraUp: Bool { showsCamera }

        /// The memory the tank already kept on `date`'s day, which saving replaces.
        func existingMemory(on date: Date) -> TankMemory? {
            tankMemories.memory(tankID: tankID, keptOnSameDayAs: date)
        }
    }

    /// The caption sheet's presentation: a value the sheet's binding clears on the way down.
    public struct CaptionSheet: Equatable, Identifiable, Sendable {
        public let id: UUID
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case alert(PresentationAction<Alert>)
        case errorAlert(ErrorAlert.Action)
        /// The camera's answer: whether there is one and Pixfin may use it.
        case cameraAccessResolved(CameraAccess)
        /// Use Photo in the system camera.
        case photoCaptured(CapturedPhoto)
        /// Cancel in the system camera.
        case cameraCancelled
        /// The camera has finished going away: the caption sheet can come up in its place.
        case cameraDismissed
        /// Over-long or multi-line caption text is cut back one turn after it was typed (see
        /// the binding case for why).
        case enforceCaptionLimit
        case saveTapped
        case cancelTapped
        /// The photo's files were written under the id, or failed to be.
        case photoSaved(Result<UUID, Error>)
        case delegate(Delegate)

        @CasePathable
        public enum Alert: Equatable, Sendable {
            /// Replace in the replace question.
            case replace
            /// Open Settings when camera access is off: Pixfin's page in iOS Settings.
            case openSettings
        }
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The memory was filed; `replaced` says it took the place of the one kept earlier that
        /// day.
        case saved(TankMemory, replaced: Bool)
        /// The flow ended with nothing saved: the replace question kept the old memory, the
        /// camera was cancelled, or the caption sheet was.
        case cancelled
    }

    @Dependency(\.cameraAccessService) var cameraAccessService
    @Dependency(\.memoryPhotoRepository) var memoryPhotoRepository
    @Dependency(\.openURL) var openURL
    @Dependency(\.uuid) var uuid
    @Dependency(\.date.now) var now

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            // Shortened one turn later rather than inline, for the creature name's reason:
            // clamping inside the binding's own write mutates the value under a field that has
            // not finished committing its text, and the field keeps the long one.
            case .binding(\.caption):
                guard state.caption != TankMemory.sanitizedCaption(state.caption) else { return .none }
                return .run { send in await send(.enforceCaptionLimit) }

            // The sheet swiped down: the same as Cancel. Saving holds the sheet up, so this is
            // never a save's own close.
            case .binding(\.captionSheet):
                guard state.captionSheet == nil else { return .none }
                return .send(.delegate(.cancelled))

            case .binding:
                return .none

            case .enforceCaptionLimit:
                state.caption = TankMemory.sanitizedCaption(state.caption)
                return .none

            case .onLoad:
                // Today's, by the device's calendar, as the tank counts its days. A flow begun just
                // before midnight and saved after it files on the new day, where nothing can be
                // kept yet, so it never replaces anything it did not ask about.
                guard state.existingMemory(on: now) == nil else {
                    state.alert = Self.replaceAlert
                    return .none
                }
                return requestCamera()

            case .alert(.presented(.replace)):
                return requestCamera()

            // The way to turn the camera back on; the flow ends, nothing kept, a turn later for
            // the reason below.
            case .alert(.presented(.openSettings)):
                guard let url = URL(string: Self.systemSettingsURLString) else {
                    return .run { send in await send(.delegate(.cancelled)) }
                }
                return .run { [openURL] send in
                    _ = await openURL(url)
                    await send(.delegate(.cancelled))
                }

            // Keep it or Not now, or the alert dismissed any other way: nothing changes.
            //
            // A turn later rather than at once. This action is sent from inside the alert
            // binding's setter, which reads the alert back when the send returns to check it
            // went. Sent at once, the delegate took the whole flow down (the tank nils
            // `memory`) within that send, the setter read a stale scoped state with the alert
            // still up, and TCA reported a binding "set to nil" whose destination wasn't.
            case .alert(.dismiss):
                return .run { send in await send(.delegate(.cancelled)) }

            case .cameraAccessResolved(.granted):
                state.showsCamera = true
                return .none

            // A memory needs its photo, so the reader is told why nothing happens and where the
            // camera is turned back on. Every time: otherwise the button would do nothing.
            case .cameraAccessResolved(.denied):
                state.alert = Self.cameraOffAlert
                return .none

            // No camera on this device: only the simulator, whose DEBUG build is granted a
            // stand-in. Nothing to take a memory with, so the flow ends.
            case .cameraAccessResolved(.unavailable):
                return .send(.delegate(.cancelled))

            case let .photoCaptured(photo):
                state.capturedPhoto = photo
                state.showsCamera = false
                return .none

            case .cameraCancelled:
                state.showsCamera = false
                return .none

            // Waits for the camera to be gone: presenting the sheet while the cover is still
            // going away is a presentation UIKit drops.
            case .cameraDismissed:
                guard state.captionSheet == nil else { return .none }
                guard state.capturedPhoto != nil else { return .send(.delegate(.cancelled)) }
                state.captionSheet = CaptionSheet(id: uuid())
                return .none

            // The sheet opens only on a photo; without one there is nothing to keep.
            case .saveTapped:
                guard state.captionSheet != nil, !state.isSaving, let photo = state.capturedPhoto else {
                    return .none
                }
                state.isSaving = true
                let photoID = uuid()
                return .run { [memoryPhotoRepository] send in
                    do {
                        try await memoryPhotoRepository.save(photo, id: photoID)
                        await send(.photoSaved(.success(photoID)))
                    } catch {
                        await send(.photoSaved(.failure(error)))
                    }
                }

            case let .photoSaved(.success(photoID)):
                state.isSaving = false
                return fileMemory(photoID: photoID, state: &state)

            // The sheet stays up, photo and line as they were, so Save can be tried again.
            case .photoSaved(.failure):
                state.isSaving = false
                return .send(.errorAlert(.show(title: Self.saveFailedTitle, message: Self.saveFailedMessage)))

            case .cancelTapped:
                guard !state.isSaving else { return .none }
                state.captionSheet = nil
                return .send(.delegate(.cancelled))

            case .alert, .errorAlert, .delegate:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
        .analytics { state, action in
            switch action {
            case .cameraAccessResolved(.denied):
                return [.track(.init(id: .memoryCameraDenied, properties: state.creatureContext))]

            // Reported off the delegate, which carries the memory as filed: the pre-base state
            // this closure sees has not filed it yet.
            case let .delegate(.saved(memory, replaced)):
                var properties = state.creatureContext
                properties[.hasPhoto] = .bool(memory.photoID != nil)
                properties[.hasCaption] = .bool(memory.caption != nil)
                properties[.replaced] = .bool(replaced)
                return [.track(.init(id: .memoryAdded, properties: properties))]

            default:
                return []
            }
        }
    }

    private func requestCamera() -> Effect<Action> {
        .run { [cameraAccessService] send in
            await send(.cameraAccessResolved(cameraAccessService.requestAccess()))
        }
    }

    /// Files the memory for today, in place of the one already kept today, and
    /// takes the sheet down.
    private func fileMemory(photoID: UUID, state: inout State) -> Effect<Action> {
        let memory = TankMemory(
            id: uuid(),
            tankID: state.tankID,
            stageIndex: state.stageIndex,
            createdAt: now,
            caption: TankMemory.normalizedCaption(state.caption),
            photoID: photoID
        )
        let replacedPhotoID = state.existingMemory(on: now)?.photoID
        let replaced = state.$tankMemories.withLock { $0.upsert(memory) }
        state.captionSheet = nil
        let saved = Effect<Action>.send(.delegate(.saved(memory, replaced: replaced)))
        // The replaced memory's photo has nothing pointing at it now: its files go, here and
        // in iCloud, rather than stay behind taking space.
        guard let replacedPhotoID, replacedPhotoID != photoID else { return saved }
        return .merge(
            saved,
            .run { [memoryPhotoRepository] _ in
                await memoryPhotoRepository.remove(id: replacedPhotoID)
            }
        )
    }
}

extension TankMemoryFeature {

    /// No destructive styling: replacing a memory is a choice the reader makes, not a loss
    /// to warn about, and nothing in Pixfin is drawn red.
    static var replaceAlert: AlertState<Action.Alert> {
        AlertState {
            TextState("TankMemory.Replace.Title", bundle: .module)
        } actions: {
            ButtonState(action: .replace) {
                TextState("TankMemory.Replace.Confirm", bundle: .module)
            }
            ButtonState(role: .cancel) {
                TextState("TankMemory.Replace.Keep", bundle: .module)
            }
        } message: {
            TextState("TankMemory.Replace.Message", bundle: .module)
        }
    }

    /// Camera access is off: plain, never red, with the one way to change it.
    static var cameraOffAlert: AlertState<Action.Alert> {
        AlertState {
            TextState("TankMemory.CameraOff.Title", bundle: .module)
        } actions: {
            ButtonState(action: .openSettings) {
                TextState("TankMemory.CameraOff.OpenSettings", bundle: .module)
            }
            ButtonState(role: .cancel) {
                TextState("TankMemory.CameraOff.NotNow", bundle: .module)
            }
        } message: {
            TextState("TankMemory.CameraOff.Message", bundle: .module)
        }
    }

    static let saveFailedTitle = TextState("TankMemory.Error.Title", bundle: .module)
    static let saveFailedMessage = TextState("TankMemory.Error.Message", bundle: .module)

    /// Pixfin's own page in the iOS Settings app, where camera access is turned back on.
    static var systemSettingsURLString: String {
        #if canImport(UIKit)
        UIApplication.openSettingsURLString
        #else
        "app-settings:"
        #endif
    }
}

// MARK: - View

#if os(iOS)
import UIKit

/// The flow's presentations, hung off an invisible view the tank places behind its water:
/// the replace question, the system camera (full screen) and the caption sheet.
public struct TankMemoryView: View {

    @Bindable var store: StoreOf<TankMemoryFeature>

    public init(store: StoreOf<TankMemoryFeature>) {
        self.store = store
    }

    public var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .alert($store.scope(\.alert, action: \.alert))
            .fullScreenCover(
                isPresented: $store.showsCamera,
                onDismiss: { store.send(.cameraDismissed) }
            ) {
                camera
            }
            .sheet(item: $store.captionSheet) { _ in
                TankMemoryCaptionContent(store: store)
                    // Full height only. A half-height detent ended the sheet just under the
                    // field, its counter cut off by the sheet's edge, since the photo alone takes
                    // most of half a phone.
                    .presentationDetents([.large])
                    // Held up while the photo is being written, so a swipe cannot end a save
                    // half way.
                    .interactiveDismissDisabled(store.isSaving)
            }
            .onLoad { store.send(.onLoad) }
    }

    /// The system camera, or, in a DEBUG build on the simulator (which has none, and whose
    /// camera service answers granted), a stand-in that hands back a drawn picture.
    @ViewBuilder
    private var camera: some View {
        #if DEBUG && targetEnvironment(simulator)
        SimulatorStandInCamera(
            onCapture: { store.send(.photoCaptured($0)) },
            onCancel: { store.send(.cameraCancelled) }
        )
        #else
        CameraPicker(
            onCapture: { store.send(.photoCaptured($0)) },
            onCancel: { store.send(.cameraCancelled) }
        )
        .ignoresSafeArea()
        #endif
    }
}

#if DEBUG && targetEnvironment(simulator)
/// Dev only: the camera in a simulator, which has none. A drawn landscape, a different one each
/// time, with the system camera's two answers, so the memory flow runs end to end without a
/// device. English only, like the rest of the DEBUG tooling.
private struct SimulatorStandInCamera: View {

    let onCapture: @MainActor (CapturedPhoto) -> Void
    let onCancel: @MainActor () -> Void

    @State private var picture = MemoryStandInPicture.draw(variant: Int.random(in: 0..<6))

    var body: some View {
        VStack(spacing: 24) {
            Image(uiImage: picture)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: .infinity)
            HStack {
                Button { onCancel() } label: { Text(verbatim: "Cancel") }
                Spacer()
                Text(verbatim: "Simulator camera")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Button { onCapture(CapturedPhoto(image: picture)) } label: {
                    Text(verbatim: "Use Photo").bold()
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
    }
}
#endif

/// The caption sheet: the photo, one optional line, Save and Cancel. `internal` and without
/// `.onLoad`, so the snapshot suite renders it against any state.
struct TankMemoryCaptionContent: View {

    @Bindable var store: StoreOf<TankMemoryFeature>
    @FocusState private var isCaptionFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let photo = store.capturedPhoto {
                        Image(uiImage: photo.image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .frame(maxHeight: 320)
                            .accessibilityLabel(Text("TankMemory.Photo.Label", bundle: .module))
                    }
                    captionField
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            // A drag down the content takes the keyboard away, as in Notes.
            .scrollDismissesKeyboard(.interactively)
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.TankMemory.captionSheet)
            .navigationTitle(Text("TankMemory.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        store.send(.cancelTapped)
                    } label: {
                        Text("TankMemory.Cancel", bundle: .module)
                    }
                    .disabled(store.isSaving)
                    .accessibilityIdentifier(AccessibilityID.TankMemory.cancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        store.send(.saveTapped)
                    } label: {
                        // The word stays, hidden, under the spinner, so the button keeps its
                        // width while saving rather than shrinking to the spinner's.
                        Text("TankMemory.Save", bundle: .module)
                            .opacity(store.isSaving ? 0 : 1)
                            .overlay {
                                if store.isSaving {
                                    ProgressView()
                                }
                            }
                    }
                    // The word is hidden under the spinner while saving: keep it as the name.
                    .accessibilityLabel(Text("TankMemory.Save", bundle: .module))
                    .disabled(store.isSaving)
                    .accessibilityIdentifier(AccessibilityID.TankMemory.save)
                }
            }
            .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        }
    }

    /// The line's field, under a visible label that says it is optional ("Add a line
    /// (optional)"), with an example of such a line greyed out in it, so the reader sees both
    /// what to write and that they need not write anything. The label is also the field's name
    /// to VoiceOver, which does not read the placeholder as one.
    private var captionField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("TankMemory.Caption.Label", bundle: .module)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            // `prompt:` plus a label closure: the title overload takes no `bundle:`.
            TextField(
                text: $store.caption,
                prompt: Text("TankMemory.Caption.Prompt", bundle: .module)
            ) {
                Text("TankMemory.Caption.Label", bundle: .module)
            }
            .textFieldStyle(.roundedBorder)
            .submitLabel(.done)
            .focused($isCaptionFocused)
            .accessibilityIdentifier(AccessibilityID.TankMemory.captionField)
            CharacterCountLabel(
                count: store.caption.count,
                limit: TankMemory.captionMaxLength
            )
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

#Preview("Caption") {
    var state = TankMemoryFeature.State(tankID: UUID(), stageIndex: 1, tankMemories: Shared(value: []))
    state.capturedPhoto = CapturedPhoto(image: UIImage(systemName: "photo")!)
    state.captionSheet = .init(id: UUID())
    return TankMemoryCaptionContent(
        store: Store(initialState: state) { TankMemoryFeature() }
    )
}

#endif
