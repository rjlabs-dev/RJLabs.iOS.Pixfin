import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// One memory for the running tank's current stage: a photo from the system camera and an
/// optional line, or the line alone where there is no camera or access to it was refused.
///
/// The flow, once the tank presents it:
/// 1. **Replace?** When the stage already has a memory, a plain alert asks first (Replace /
///    Keep it). Keeping it ends the flow with nothing changed.
/// 2. **Camera.** Access is asked for (the system prompt only while it has never been
///    answered). Granted, the system camera comes up full screen, with its own shutter, Retake
///    and Use Photo; cancelling it ends the flow. Refused, the caption sheet opens with no
///    photo, saying once per install where camera access is turned back on. No camera at all,
///    it opens with no photo and nothing to say about it.
/// 3. **Caption.** A small sheet with the photo and one optional line: Save files the memory
///    (`tankMemories`), replacing the stage's earlier one if the reader agreed to; Cancel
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
        /// The stage the memory is for: the creature's when the flow began.
        let stageIndex: Int
        /// The tank's shared creature context, for this flow's events.
        let creatureContext: [AnalyticsParameterId: AnalyticsValue]
        @Shared var tankMemories: [TankMemory]
        @Shared var cameraNoteShown: Bool
        /// The replace question, while it is asked.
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
            tankMemories: Shared<[TankMemory]> = Shared(wrappedValue: [], .tankMemories),
            cameraNoteShown: Shared<Bool> = Shared(wrappedValue: false, .tankMemoryCameraNoteShown)
        ) {
            self.tankID = tankID
            self.stageIndex = stageIndex
            self.creatureContext = creatureContext
            self._tankMemories = tankMemories
            self._cameraNoteShown = cameraNoteShown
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

        /// The memory already kept for this stage, which saving replaces.
        var existingMemory: TankMemory? {
            tankMemories.memory(tankID: tankID, stageIndex: stageIndex)
        }
    }

    /// The caption sheet's presentation: a value the sheet's binding clears on the way down.
    public struct CaptionSheet: Equatable, Identifiable, Sendable {
        public let id: UUID
        /// Whether the sheet says camera access is off and where to turn it on.
        let showsCameraNote: Bool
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
        /// The camera note's way into Pixfin's page in iOS Settings.
        case openSettingsTapped
        /// The photo's files were written under the id, or failed to be.
        case photoSaved(Result<UUID, Error>)
        case delegate(Delegate)

        @CasePathable
        public enum Alert: Equatable, Sendable {
            /// Replace in the replace question.
            case replace
        }
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The memory was filed; `replaced` says it took the place of the stage's earlier one.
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
                guard state.existingMemory == nil else {
                    state.alert = Self.replaceAlert
                    return .none
                }
                return requestCamera()

            case .alert(.presented(.replace)):
                return requestCamera()

            // Keep it, or the alert dismissed any other way: the old memory stays.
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

            case .cameraAccessResolved(.denied):
                // Said once per install: a reader who refused the camera is not told again on
                // every memory.
                let showsNote = !state.cameraNoteShown
                state.$cameraNoteShown.withLock { $0 = true }
                state.captionSheet = CaptionSheet(id: uuid(), showsCameraNote: showsNote)
                return .none

            case .cameraAccessResolved(.unavailable):
                state.captionSheet = CaptionSheet(id: uuid(), showsCameraNote: false)
                return .none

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
                state.captionSheet = CaptionSheet(id: uuid(), showsCameraNote: false)
                return .none

            case .saveTapped:
                guard state.captionSheet != nil, !state.isSaving else { return .none }
                guard let photo = state.capturedPhoto else {
                    return fileMemory(photoID: nil, state: &state)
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

            case .openSettingsTapped:
                guard let url = URL(string: Self.systemSettingsURLString) else { return .none }
                return .run { [openURL] _ in _ = await openURL(url) }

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

    /// Files the memory for the flow's stage, in place of the one already kept for it, and
    /// takes the sheet down.
    private func fileMemory(photoID: UUID?, state: inout State) -> Effect<Action> {
        let memory = TankMemory(
            id: uuid(),
            tankID: state.tankID,
            stageIndex: state.stageIndex,
            createdAt: now,
            caption: TankMemory.normalizedCaption(state.caption),
            photoID: photoID
        )
        let replaced = state.$tankMemories.withLock { $0.upsert(memory) }
        state.captionSheet = nil
        return .send(.delegate(.saved(memory, replaced: replaced)))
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
                CameraPicker(
                    onCapture: { store.send(.photoCaptured($0)) },
                    onCancel: { store.send(.cameraCancelled) }
                )
                .ignoresSafeArea()
            }
            .sheet(item: $store.captionSheet) { sheet in
                TankMemoryCaptionContent(store: store, showsCameraNote: sheet.showsCameraNote)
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
}

/// The caption sheet: the photo, one optional line, Save and Cancel. `internal` and without
/// `.onLoad`, so the snapshot suite renders it against any state.
struct TankMemoryCaptionContent: View {

    @Bindable var store: StoreOf<TankMemoryFeature>
    let showsCameraNote: Bool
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
                    if showsCameraNote {
                        cameraNote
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

    /// Camera access is off: said plainly, in the sheet's secondary ink (never red), with the
    /// way to turn it back on.
    private var cameraNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("TankMemory.CameraOff.Message", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                store.send(.openSettingsTapped)
            } label: {
                Text("TankMemory.CameraOff.OpenSettings", bundle: .module)
                    .font(.subheadline.weight(.semibold))
            }
            .accessibilityIdentifier(AccessibilityID.TankMemory.openSettings)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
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

#Preview("Caption, no camera") {
    var state = TankMemoryFeature.State(tankID: UUID(), stageIndex: 1, tankMemories: Shared(value: []))
    state.captionSheet = .init(id: UUID(), showsCameraNote: true)
    return TankMemoryCaptionContent(
        store: Store(initialState: state) { TankMemoryFeature() },
        showsCameraNote: true
    )
}

#endif
