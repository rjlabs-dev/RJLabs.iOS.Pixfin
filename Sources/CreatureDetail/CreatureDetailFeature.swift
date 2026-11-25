import Analytics
import AppDependencies
import ComposableArchitecture
import Encyclopedia
import MemoryUI
import Models
import Morph
import SharedUI
import Sharing
import SwiftUI

/// The per-tank creature detail sheet, opened by tapping the creature's name.
///
/// Renders the active tank's creature at its current growth stage, lets the
/// user rename it in place (renames write through to `currentTank` and are
/// allowed any time before tank archival; gallery records are name-frozen),
/// shows the per-tank effort grid (days, steps), the tank's memories
/// (MemoryUI's `MemoriesSection`, read only), and the full species reference
/// reused from the Encyclopedia.
///
/// **The colour row opens the colour-morph sheet, nested over this one.** It
/// took over from the 56pt morph circle that stood on the tank above the steps
/// panel: the tank keeps only the water and the panel, and the creature's
/// sheet is where everything about the creature already lives - its name, its
/// stage, its species. The sheet is this feature's own rather than Tank's
/// because SwiftUI presents one sheet per presenter, and Tank's slot is an
/// ancestor of this one. A morph is free and a plain field write, so there is
/// nothing to hand up: the apply goes through the same `sharedTank` writer the
/// rename uses, under the same id guard.
///
/// **Rename commits through `@Shared(.currentTank)`**, not via a delegate
/// chain up through `CreatureSimulationFeature` and `TankFeature`. The sheet
/// already needs `Sharing` + `AppDependencies` for the lifetime-steps stat,
/// so taking the shared `currentTank` writer here cuts ~30 lines of plumbing
/// off two other features. Trade-off: rename is *not* committed if the user
/// dismisses with a swipe-down — only `closeTapped` (the X button) writes
/// through; there is no `onSubmit` on the field and never was. That matches "tap X to keep,
/// swipe away to discard" intuition and avoids per-keystroke writes to the
/// file-backed tank slice.
@Reducer
public struct CreatureDetailFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {

        /// Snapshot of the tank at sheet-presentation time. Drives every
        /// piece of the layout that isn't editable (species, stats, hero
        /// gradient). Stale-by-design once the sheet is open — write-back
        /// goes through `sharedTank` so other features still see updates.
        public let tank: Tank

        /// Current growth-stage index passed in by the simulation feature
        /// at presentation time. Drives the hero sprite so the sheet shows
        /// the same stage the scene is showing — derived from
        /// `CreatureSimulationFeature.State.stageIndex`, the stage the scene
        /// draws, which follows the steps bar as drawn rather than the live
        /// count. Recomputing it here from the step count could show an older
        /// creature than the one swimming behind the sheet while the bar is
        /// still travelling to a line the steps have already crossed.
        public let stageIndex: Int

        /// In-progress edit of `tank.companionName`. The TextField binds to
        /// this via `BindingReducer`; commit happens at `closeTapped`.
        var draftName: String

        /// Live writer for the active tank. Written by `closeTapped` when
        /// the trimmed draft differs from the snapshot's name and is
        /// non-empty (an empty/whitespace-only draft means "I changed my
        /// mind"; we don't blank out the user's chosen name).
        @Shared public var sharedTank: Tank?

        /// Lifetime HealthKit step count, read for the per-tank steps stat
        /// (`currentLifetimeSteps - tank.tankStartStepsSnapshot`).
        @Shared public var lifetimeSteps: Int

        /// The morph the creature is wearing, or nil for the species' own
        /// colouring. Starts as the snapshot's and follows every apply made from
        /// this sheet, so the hero, the caption and the colour row redraw on the
        /// creature the user just chose rather than on the one the sheet opened on.
        var variantID: String?

        /// Every morph the species offers that has art for every stage, resolved
        /// on load. Empty hides the colour row, as does a completed tank.
        var availableMorphs: [CreatureVariant] = []

        /// The colour-morph sheet, opened by the colour row.
        @Presents var morphSheet: MorphFeature.State?

        /// The reader's tier, for `is_premium` on `morph_applied` - the cohort,
        /// never a gate: every morph is free.
        @Shared var entitlement: Entitlement

        /// Every memory kept from every tank; the sheet shows this tank's (`memories`). Read
        /// only: memories are made from the tank's camera button and never edited here.
        @Shared var tankMemories: [TankMemory]

        /// The memories' thumbnails as HEIC data, by photo id, as they load. A photo whose
        /// thumbnail has not loaded, or failed to, draws a placeholder.
        var thumbnails: [UUID: Data] = [:]

        /// The full-screen viewer, opened by tapping a memory's card; nil while it is down.
        var memoryViewer: MemoryViewer?

        /// The memory the viewer is showing, which a swipe between pages moves.
        var viewedMemoryID: TankMemory.ID?

        /// Full-size photos as HEIC data, by photo id, read when the viewer first shows each
        /// one. Until one arrives the viewer draws its thumbnail.
        var photos: [UUID: Data] = [:]

        /// Photos whose full-size file could not be read, so the viewer stops waiting for them.
        var unreadablePhotos: Set<UUID> = []

        /// Photos whose full-size file is only in iCloud, which could not be reached: the
        /// viewer says so under the thumbnail, and asks again each time the photo is shown.
        var offlinePhotos: Set<UUID> = []

        public init(
            tank: Tank,
            stageIndex: Int = 0,
            sharedTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            entitlement: Shared<Entitlement> = Shared(wrappedValue: .notSubscribed, .iapEntitlements),
            tankMemories: Shared<[TankMemory]> = Shared(wrappedValue: [], .tankMemories)
        ) {
            self.tank = tank
            self.stageIndex = stageIndex
            self.draftName = tank.companionName
            self.variantID = tank.variantID
            self._sharedTank = sharedTank
            self._lifetimeSteps = lifetimeSteps
            self._entitlement = entitlement
            self._tankMemories = tankMemories
        }

        /// This tank's memories, one per day, in the order they were kept.
        var memories: [TankMemory] {
            tankMemories.memories(ofTank: tank.id)
        }

        /// Whether the sheet has a Memories section: a running tank always does, where an
        /// empty one says how a memory is made; a completed tank only when it kept some, since
        /// its memories are frozen and a hint there would point at a button it no longer has.
        var showsMemories: Bool {
            !memories.isEmpty || !tank.isCompleted
        }

        /// Whether the colour row is on the sheet: a running tank whose species
        /// offers a morph. A morph is editable until the tank completes and
        /// frozen once it archives.
        var showsMorphRow: Bool {
            !tank.isCompleted && !availableMorphs.isEmpty
        }

        /// Per-tank step delta, clamped to ≥ 0 — defensive against a stale
        /// snapshot whose snapshot exceeds the live counter (e.g., a HealthKit
        /// reset).
        public var stepsSoFar: Int { max(0, lifetimeSteps - tank.tankStartStepsSnapshot) }

        /// Calendar-days elapsed since the tank started, given `now`. Counts
        /// calendar transitions rather than 24-hour buckets, so a tank
        /// started yesterday at 11pm reads as "Day 2" today at 7am rather
        /// than "Day 1" — matches the day-counter convention used elsewhere
        /// on the home tab. Clamped to ≥ 1 because a brand-new tank is
        /// "Day 1," not "Day 0."
        ///
        /// `now` is injected so tests can pin the result deterministically;
        /// the live view passes `Date()`.
        public func daysOnTank(now: Date) -> Int {
            let cal = Calendar.current
            let startDay = cal.startOfDay(for: tank.startedAt)
            let today = cal.startOfDay(for: now)
            let elapsed = (cal.dateComponents([.day], from: startDay, to: today).day ?? 0) + 1
            return max(1, elapsed)
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case closeTapped
        /// The colour row was tapped: opens the colour-morph sheet on the
        /// creature's current colouring.
        case morphRowTapped
        case morphSheet(PresentationAction<MorphFeature.Action>)

        /// Internal - shortens `draftName` to the cap. Dispatched by the binding
        /// case as an *effect* rather than clamping inline, and that indirection
        /// is the whole fix: see the note there.
        case enforceNameLimit

        /// A memory's thumbnail came back from the photo repository, or failed to.
        case thumbnailLoaded(photoID: UUID, Result<Data, Error>)

        /// A memory's card was tapped: the viewer opens on it, full screen.
        case memoryTapped(TankMemory.ID)
        /// The viewer's close button.
        case memoryViewerCloseTapped
        /// The viewer's Share: the memory on screen, as a share card.
        case memoryShareTapped(TankMemory.ID)
        /// A memory's full-size photo came back from the photo repository, or failed to.
        case photoLoaded(photoID: UUID, Result<Data, Error>)

        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case dismissed
    }

    /// The full-screen memory viewer's presentation, keyed by the memory it opened on.
    public struct MemoryViewer: Equatable, Identifiable, Sendable {
        public let id: TankMemory.ID
    }

    @Dependency(\.variantRepository) var variantRepository
    @Dependency(\.memoryPhotoRepository) var memoryPhotoRepository
    @Dependency(\.journeyRepository) var journeyRepository
    @Dependency(\.sharingService) var sharingService
    @Dependency(\.calendar) var calendar
    @Dependency(\.healthKitService) var healthKitService

    /// Reads the full-size photo of `memoryID`, unless it has none or it is read already.
    private func loadPhoto(for memoryID: TankMemory.ID, state: State) -> Effect<Action> {
        guard
            let photoID = state.memories.first(where: { $0.id == memoryID })?.photoID,
            state.photos[photoID] == nil,
            !state.unreadablePhotos.contains(photoID)
        else { return .none }
        return .run { [memoryPhotoRepository] send in
            do {
                let data = try await memoryPhotoRepository.loadPhoto(id: photoID)
                await send(.photoLoaded(photoID: photoID, .success(data)))
            } catch {
                await send(.photoLoaded(photoID: photoID, .failure(error)))
            }
        }
    }

    /// The share card for `memoryID`, or `nil` when the sheet does not hold it or has read
    /// none of its picture yet.
    private func shareData(for memoryID: TankMemory.ID, state: State) -> MemoryShareData? {
        guard let memory = state.memories.first(where: { $0.id == memoryID }) else { return nil }
        let species = state.tank.companionSpecies
        return MemoryShareData.make(
            memory: memory,
            theme: species.theme,
            scene: journeyRepository.scene(
                journeyID: state.tank.journeyID,
                theme: species.theme,
                progress: MemoryShareData.journeyProgress(species: species, stageIndex: memory.stageIndex)
            ),
            photos: state.photos,
            thumbnails: state.thumbnails
        )
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            // Re-derived on every open rather than handed in: the species is
            // fixed for the sheet's life, and the art gate's answer changes the
            // day a morph's sprites ship.
            case .onLoad:
                let species = state.tank.companionSpecies
                state.availableMorphs = variantRepository
                    .variants(forSpeciesID: species.id)
                    .filter { species.resolvesEveryStage(variant: $0.id) }
                // Each memory's thumbnail, read off the main actor one by one as the sheet
                // opens; the cards draw as they arrive.
                let photoIDs = state.memories.map(\.photoID)
                guard !photoIDs.isEmpty else { return .none }
                return .run { [memoryPhotoRepository] send in
                    for photoID in photoIDs {
                        do {
                            let data = try await memoryPhotoRepository.loadThumbnail(id: photoID)
                            await send(.thumbnailLoaded(photoID: photoID, .success(data)))
                        } catch {
                            await send(.thumbnailLoaded(photoID: photoID, .failure(error)))
                        }
                    }
                }

            case let .thumbnailLoaded(photoID, .success(data)):
                state.thumbnails[photoID] = data
                return .none

            // A missing or unreadable file keeps the card's placeholder: the memory and its
            // line are still there.
            case .thumbnailLoaded(_, .failure):
                return .none

            case let .memoryTapped(memoryID):
                guard state.memories.contains(where: { $0.id == memoryID }) else { return .none }
                state.memoryViewer = MemoryViewer(id: memoryID)
                state.viewedMemoryID = memoryID
                return loadPhoto(for: memoryID, state: state)

            // A swipe to another memory reads its photo, the first time it is shown.
            case .binding(\.viewedMemoryID):
                guard let memoryID = state.viewedMemoryID else { return .none }
                return loadPhoto(for: memoryID, state: state)

            case .memoryViewerCloseTapped:
                state.memoryViewer = nil
                state.viewedMemoryID = nil
                return .none

            // The picture the viewer is showing (full size, else the thumbnail) under the steps
            // walked that day, read from Health now, on the water the creature swam in that day.
            // Nothing to share until the picture is read.
            case let .memoryShareTapped(memoryID):
                guard let share = shareData(for: memoryID, state: state) else { return .none }
                return .run { [sharingService, healthKitService, calendar] _ in
                    var share = share
                    share.steps = await healthKitService.steps(onDayOf: share.date, calendar: calendar)
                    await sharingService.share(.memory(share))
                }

            case let .photoLoaded(photoID, .success(data)):
                state.offlinePhotos.remove(photoID)
                state.photos[photoID] = data
                return .none

            // The viewer keeps drawing the thumbnail, or the placeholder.
            case let .photoLoaded(photoID, .failure(error)):
                if (error as? MemoryPhotoError) == .needsConnection {
                    state.offlinePhotos.insert(photoID)
                } else {
                    state.unreadablePhotos.insert(photoID)
                }
                return .none

            case .morphRowTapped:
                guard state.showsMorphRow else { return .none }
                state.morphSheet = MorphFeature.State(
                    species: state.tank.companionSpecies,
                    variants: state.availableMorphs,
                    entryPoint: .creatureDetail,
                    // Open on the creature actually in the tank, so the CTA
                    // never re-applies a colouring it is not wearing.
                    selecting: state.variantID,
                    entitlement: state.$entitlement
                )
                return .none

            // A field write and a sprite swap: a morph is pigment, so changing
            // one on a creature that has swum for days abandons nothing. Nil is
            // the way back to the species' own colouring.
            case let .morphSheet(.presented(.delegate(.applied(variantID)))):
                state.morphSheet = nil
                guard !state.tank.isCompleted else { return .none }
                let tankID = state.tank.id
                var wrote = false
                state.$sharedTank.withLock { live in
                    // The tank may have completed, or another surface started a
                    // new one, while this sheet was open: only the same running
                    // tank takes the colour.
                    guard let current = live, current.id == tankID, !current.isCompleted else { return }
                    live?.variantID = variantID
                    wrote = true
                }
                if wrote { state.variantID = variantID }
                return .none

            case .morphSheet(.presented(.delegate(.dismissed))):
                state.morphSheet = nil
                return .none

            case .morphSheet:
                return .none

            // Over-long input is let INTO state and shortened one turn later,
            // rather than clamped inline here - the long way round, and the only
            // thing that works.
            //
            // Clamping inline runs re-entrantly inside the `TextField`'s own
            // setter: `BindingReducer()` is applying the write the field just
            // made, so shortening the value there mutates it underneath a field
            // that has not finished committing its text and will overwrite it
            // when the call returns. The state ends up correct and the field does
            // not. The net change is also 32 -> 33 -> 32 inside one transaction,
            // so observation sees nothing move and no re-render corrects it.
            //
            // Hopping through `.run` puts the shortening in a later transaction,
            // after the setter's stack has unwound, so the field is between edits
            // and takes the value.
            case .binding(\.draftName):
                guard state.draftName != Tank.sanitizedCompanionName(state.draftName) else {
                    return .none
                }
                return .run { send in await send(.enforceNameLimit) }

            // Length is counted in Characters (grapheme clusters), so an emoji
            // costs the user one - the same one they see on screen. Newlines go
            // too: the field wraps, so its return key inserts one.
            case .enforceNameLimit:
                state.draftName = Tank.sanitizedCompanionName(state.draftName)
                return .none

            case .binding:
                return .none

            case .closeTapped:
                // Commit the rename if (a) the draft has non-whitespace
                // content and (b) it actually differs from the snapshot's
                // name. Both checks matter: an empty draft is a discard,
                // and an unchanged draft is a no-op write we'd rather not
                // do (each write to a file-backed shared key hits disk in
                // Release builds).
                // Clamped again here rather than trusted from the binding path:
                // the shortening above lands a turn later, so a paste followed
                // straight away by the X can commit before it runs. Prefix first,
                // then trim, so what is written is what the field was showing.
                let trimmed = Tank.sanitizedCompanionName(state.draftName)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, trimmed != state.tank.companionName {
                    // `id`-equality guards against a race where the user
                    // started a new tank from a different surface while
                    // this sheet was still mounted — don't rename the
                    // wrong creature.
                    state.$sharedTank.withLock { live in
                        if live?.id == state.tank.id {
                            live?.companionName = trimmed
                        }
                    }
                }
                return .send(.delegate(.dismissed))

            case .delegate:
                return .none
            }
        }
        .ifLet(\.$morphSheet, action: \.morphSheet) { MorphFeature() }
        .analytics { state, action in
            switch action {
            // Mirrors the reducer's guard: a tap on a memory this tank does not hold opens
            // nothing, so it reports nothing.
            case let .memoryTapped(memoryID):
                guard let memory = state.memories.first(where: { $0.id == memoryID }) else { return [] }
                return [.track(.memoryViewed(
                    memory,
                    species: state.tank.companionSpecies,
                    journeyID: state.tank.journeyID,
                    source: .creatureDetail
                ))]

            // Mirrors the reducer's guard: a share that brings up no sheet reports nothing.
            case let .memoryShareTapped(memoryID):
                guard
                    let memory = state.memories.first(where: { $0.id == memoryID }),
                    MemoryShareData.canShare(memory, photos: state.photos, thumbnails: state.thumbnails)
                else { return [] }
                return [.track(.memoryShareTapped(
                    memory,
                    species: state.tank.companionSpecies,
                    journeyID: state.tank.journeyID,
                    source: .creatureDetail
                ))]

            // Pre-base, so the tank still wears the morph it had: the outgoing one
            // is what a revert names. Mirrors the reducer's guards, so an apply that
            // writes nothing reports nothing.
            case let .morphSheet(.presented(.delegate(.applied(variantID)))):
                guard
                    !state.tank.isCompleted,
                    let live = state.sharedTank,
                    live.id == state.tank.id,
                    !live.isCompleted
                else { return [] }
                // Taking a morph off is its own event rather than a `morph_applied`
                // with no morph: that one is the funnel's terminal step, and a change
                // of mind does not complete it.
                var properties: [AnalyticsParameterId: AnalyticsValue] = [
                    .tankId:          .string(state.tank.id.uuidString),
                    .speciesId:       .string(state.tank.companionSpecies.id),
                    .tankOrdinal:     .int(state.tank.tankOrdinal),
                    .morphEntryPoint: .string(MorphEntryPoint.creatureDetail.rawValue),
                    .isPremium:       .bool(state.entitlement.isPremium),
                ]
                // Absent rather than blank: an empty string reads as its own variety.
                if let reported = variantID ?? state.variantID {
                    properties[.variantId] = .string(reported)
                }
                return [.track(.init(
                    id: variantID == nil ? .morphReverted : .morphApplied,
                    properties: properties
                ))]
            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct CreatureDetailView: View {

    @Bindable var store: StoreOf<CreatureDetailFeature>

    public init(store: StoreOf<CreatureDetailFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                CreatureDetailContent(
                    tank: store.tank,
                    variantID: store.variantID,
                    stageIndex: store.stageIndex,
                    draftName: $store.draftName,
                    morphChoiceCount: store.showsMorphRow ? store.availableMorphs.count : 0,
                    onMorphRowTapped: { store.send(.morphRowTapped) },
                    showsMemories: store.showsMemories,
                    memories: store.memories,
                    thumbnails: store.thumbnails,
                    onMemoryTapped: { store.send(.memoryTapped($0)) },
                    stepsSoFar: store.stepsSoFar,
                    // `store.daysOnTank(now:)` would route through the
                    // `@ObservableState` macro's dynamic-member-lookup,
                    // which only resolves *properties* — methods with
                    // arguments need a direct hop through `store.state`.
                    daysOnTank: store.state.daysOnTank(now: Date())
                )
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                .containerRelativeFrame(.horizontal)
            }
            .background(.background)
            // Takes over from the return key, which the wrapping name field no
            // longer submits with - and is the better affordance anyway on a
            // sheet this tall.
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier(AccessibilityID.CreatureDetail.root)
            .navigationTitle(Text("CreatureDetail.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.CreatureDetail.close)
                }
            }
        }
        // Nested over this sheet: a presenter shows one sheet at a time, and the
        // tank's own slot is the one presenting this.
        .sheet(item: $store.scope(state: \.morphSheet, action: \.morphSheet)) { childStore in
            MorphView(store: childStore)
        }
        // A memory full size, over the sheet, from its card.
        .fullScreenCover(item: $store.memoryViewer) { _ in
            MemoryViewerView(
                tankStartedAt: store.tank.startedAt,
                memories: store.memories,
                selection: $store.viewedMemoryID,
                photos: store.photos,
                thumbnails: store.thumbnails,
                unreadablePhotos: store.unreadablePhotos,
                offlinePhotos: store.offlinePhotos,
                onShare: { store.send(.memoryShareTapped($0)) },
                onClose: { store.send(.memoryViewerCloseTapped) }
            )
        }
        .onLoad { store.send(.onLoad) }
        // iPad: full-page card instead of the small default sheet (iPhone unaffected).
        .presentationSizing(.page)
    }
}

/// Inner content block extracted from `CreatureDetailView` so snapshot
/// tests can render it directly via `.image(layout: .sizeThatFits)`
/// without fighting `ScrollView`'s lack of intrinsic height — same
/// pattern Gallery's `GalleryEntryContent` uses.
struct CreatureDetailContent: View {

    /// Only so the name field's "Done" key can resign it. The sheet does not
    /// auto-focus - the user taps into the field themselves.
    @FocusState private var isNameFocused: Bool

    let tank: Tank
    /// The morph the creature is wearing - the state's, which follows an apply
    /// made from this sheet, rather than the snapshot tank's.
    let variantID: String?
    let stageIndex: Int
    @Binding var draftName: String
    /// How many morphs the colour row offers; 0 hides the row (no morph on
    /// offer, or a completed tank).
    var morphChoiceCount: Int = 0
    var onMorphRowTapped: () -> Void = {}
    /// Whether the Memories section is drawn (`State.showsMemories`). Off by default, so a
    /// caller that says nothing about memories draws the sheet as it was.
    var showsMemories: Bool = false
    /// This tank's memories in the order they were kept, and their thumbnails by photo id.
    var memories: [TankMemory] = []
    var thumbnails: [UUID: Data] = [:]
    var onMemoryTapped: (TankMemory.ID) -> Void = { _ in }
    let stepsSoFar: Int
    /// Precomputed calendar-day count from `State.daysOnTank(now:)`. Passed
    /// in (rather than recomputed via `Date()` inside the View) so snapshot
    /// tests can pin it deterministically.
    let daysOnTank: Int

    var body: some View {
        VStack(spacing: 24) {
            hero
            VStack(spacing: 6) {
                nameField
                characterCount
            }
            speciesCaption
            if morphChoiceCount > 0 {
                morphRow
            }
            statsGrid
            if showsMemories {
                MemoriesSection(
                    tankStartedAt: tank.startedAt,
                    memories: memories,
                    thumbnails: thumbnails,
                    onMemoryTapped: onMemoryTapped
                )
            }
            SpeciesInfoSections(species: tank.companionSpecies, variantID: variantID)
        }
        .frame(maxWidth: .infinity)
    }

    /// The door to the colour-morph sheet: the creature's hero in its current
    /// colouring, what that colouring is called, and a chevron. Built like the
    /// naming step's morph row so the two doors to one sheet look alike, on this
    /// sheet's plain background rather than over water.
    ///
    /// Under the species caption, because a morph is the next answer to "what
    /// is this creature" after its species.
    private var morphRow: some View {
        Button(action: onMorphRowTapped) {
            HStack(spacing: 12) {
                morphThumbnail
                VStack(alignment: .leading, spacing: 2) {
                    Text("CreatureDetail.Morph.Caption", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Group {
                        if let variantID {
                            CreatureVariant.displayNameText(id: variantID)
                        } else {
                            Text("CreatureDetail.Morph.Choices \(morphChoiceCount)", bundle: .module)
                        }
                    }
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            // Inside the label: a plain button hit-tests only drawn content, so
            // without it the gap beside the Spacer would take no tap.
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(AccessibilityID.CreatureDetail.morphRow)
    }

    /// The hero in the colouring the creature wears, the species' own on a
    /// canonical tank: square and legible small, where a profile stage sprite
    /// would be a thin band across a 44pt circle.
    private var morphThumbnail: some View {
        Group {
            if let hero = tank.companionSpecies.image(.hero, variant: variantID) {
                hero.resizable().scaledToFit()
            } else {
                Image(systemName: tank.companionSpecies.symbolPlaceholder)
                    .font(.system(size: 22, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tint)
            }
        }
        .padding(5)
        .frame(width: 44, height: 44)
        .background(Circle().fill(.tertiary))
        .accessibilityHidden(true)
    }

    /// The hero card — theme gradient + the creature's current-stage sprite,
    /// and nothing else. The species names sit in `speciesCaption` below, and
    /// the given name is the editable field between them.
    ///
    /// Mirrors the Gallery entry detail's visual treatment, with one deliberate
    /// difference: that hero carries the creature's given name over the art,
    /// because there it is frozen and uneditable. Here it has to be a field.
    ///
    /// The sprite is the **active** stage (whatever the tank has the creature
    /// at right now), not the mature stage — this is the live tank, not an
    /// archived memory.
    private var hero: some View {
        ZStack {
            ThemeBackdrop(tank.companionSpecies.theme)
            creatureArt
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: CreatureHeroArt.Metrics.heroCard.bandHeight)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// What the creature *is*, beneath the card rather than on it.
    ///
    /// These two lines lived in the hero overlay, which left the artwork
    /// carrying taxonomy in white text over whatever the sprite happened to be
    /// doing. The card is the portrait; the species belongs to the reference
    /// material below it, where it reads in normal semantic colours.
    ///
    /// Centred rather than leading-aligned, unlike the gallery entry's: it sits
    /// directly under the name field, which is centred, and a leading caption
    /// beneath a centred title reads as a mistake.
    /// A morph takes the top line and demotes the species to the second, so a
    /// creature wearing one is named as what it is. "Goldfish" over
    /// "Carassius auratus" is not wrong for a Shubunkin - it is just not the
    /// answer to "what am I raising", which is the question this caption exists
    /// to answer.
    ///
    /// The demoted line is a concatenation rather than a third row: the middle
    /// dot is the separator the day counter already uses, and it keeps the
    /// caption at the two lines it has always been.
    private var speciesCaption: some View {
        VStack(spacing: 2) {
            if let variantID {
                CreatureVariant.displayNameText(id: variantID)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                // One `Text` built by interpolation rather than `+`, which
                // iOS 26 deprecates - and the separator is the catalog's, so
                // ja and both zh get their fullwidth interpunct instead of the
                // spaced middle dot that was hardcoded here.
                tank.companionSpecies
                    .nameWithScientificNameText(font: .subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                tank.companionSpecies.displayNameText
                    .font(.title3.weight(.semibold))
                    // Catalog-bounded (25 characters at the German longest), so
                    // both lines wrap freely. The fixedSize is the documented
                    // guard against a Text collapsing to one line and
                    // tail-truncating when its height proposal is ambiguous,
                    // which is how the offscreen snapshot path proposes.
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: tank.companionSpecies.scientificName)
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        // The lines read as one identity phrase ("Shubunkin, Goldfish ·
        // Carassius auratus").
        .accessibilityElement(children: .combine)
    }

    /// Sprite for the creature's current growth stage.
    ///
    /// `CreatureHeroArt` carries the width cap that keeps a long thin early
    /// stage centred at its own resolution instead of stretched across the card,
    /// and the SF Symbol fallback for a stage whose imageset hasn't shipped or a
    /// species whose stages are malformed-empty.
    private var creatureArt: some View {
        CreatureHeroArt(
            species: tank.companionSpecies,
            stage: currentStage,
            variantID: variantID,
            metrics: .heroCard
        )
    }

    /// The growth stage the creature is currently at. Reads the parent-pushed
    /// `stageIndex` (the canonical stage from `CreatureSimulationFeature`)
    /// and looks up the matching `GrowthStage`, clamping defensively against
    /// an out-of-range value from stale state.
    private var currentStage: GrowthStage? {
        guard !tank.companionSpecies.growthStages.isEmpty else { return nil }
        return tank.companionSpecies.growthStage(at: stageIndex)
    }

    /// Inline rename affordance — the active-tank rename window. A plain
    /// `TextField` styled with a round-rect material background so it reads
    /// as a tappable input, not just text. The placeholder when the field is
    /// empty is the species id lowercase (e.g. `goldfish`), matching the
    /// default-name convention everywhere else; the accessibility label is
    /// the localized "Name your creature" string.
    ///
    /// Uses the label-builder `TextField` overload (rather than the
    /// `titleKey:` overload) so the localization key resolves against this
    /// feature's `Bundle.module`. The `titleKey:` overload doesn't accept
    /// a bundle, so it can only find strings in the consuming target's
    /// bundle — fine for one-target apps, wrong for SPM-target features.
    private var nameField: some View {
        TextField(
            text: $draftName,
            prompt: tank.companionSpecies.displayNameText,
            // Vertical, so the field WRAPS instead of scrolling. A single-line
            // field shows a long name as "Goldfishyyyyyy…" and hides the rest
            // behind a cursor the user has to drag - on the one screen whose
            // whole subject is the name they chose. At `.title` bold a
            // 32-character name is ~490 pt against ~318 of field, so it needs
            // two lines; three is headroom for the largest type sizes.
            axis: .vertical
        ) {
            Text("CreatureDetail.NamePlaceholder", bundle: .module)
        }
        .lineLimit(1...3)
        .font(.title.bold())
        .multilineTextAlignment(.center)
        .textInputAutocapitalization(.words)
        .autocorrectionDisabled(true)
        // The key reads "Done" rather than the bare return arrow a wrapping field
        // gets by default. It does not submit - see `dismissesOnReturn` for what
        // actually happens when it is pressed. (The sheet's scroll view also
        // dismisses the keyboard on a drag, which is the other way out.)
        .submitLabel(.done)
        .focused($isNameFocused)
        .dismissesOnReturn(text: draftName, focus: $isNameFocused)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityIdentifier(AccessibilityID.CreatureDetail.nameField)
    }

    /// Says why the keyboard stops responding at 32 characters. The reducer
    /// clamps the binding, so typing past the cap is already a no-op - which is
    /// correct and, without this, indistinguishable from a stuck field.
    ///
    /// Reads `draftName` rather than the tank's committed name: the rename only
    /// writes through on close, so the counter has to follow what is in the
    /// field, not what is saved.
    private var characterCount: some View {
        CharacterCountLabel(
            count: draftName.count,
            limit: Tank.companionNameMaxLength
        )
        // Plain `.secondary` here, unlike the naming step's: this sheet has an
        // ordinary `.background` behind it rather than the water scene.
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    /// The tank's day and the stage the creature is drawn at - the two things the tank itself
    /// no longer prints, so a tap on the creature answers them - over its steps. The stage
    /// cell is full width: a stage name is a word, and some run long in German.
    private var statsGrid: some View {
        VStack(spacing: 12) {
            if let currentStage {
                StatCell(
                    value: Text(LocalizedStringKey(currentStage.nameKey), bundle: .sharedUI),
                    labelKey: "CreatureDetail.Stats.Stage"
                )
            }
            HStack(spacing: 12) {
                StatCell(
                    value: Text(verbatim: String(daysOnTank)),
                    labelKey: "CreatureDetail.Stats.Days"
                )
                StatCell(
                    value: Text(verbatim: String(stepsSoFar)),
                    labelKey: "CreatureDetail.Stats.Steps"
                )
            }
        }
    }
}

private struct StatCell: View {
    let value: Text
    let labelKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            value
                .font(.title2.bold())
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(labelKey, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        // One element ("5, Days") instead of value + label as two VoiceOver stops.
        .accessibilityElement(children: .combine)
    }
}
