import Analytics
import AppDependencies
import ComposableArchitecture
import Encyclopedia
import Foundation
import MemoryUI
import Models
import SharedUI
import SwiftUI

/// Detail view for a single archived creature: the species hero card, the
/// user's chosen name, the per-tank stats grid, the tank's memories (only
/// when it kept any; frozen and read only, a tap opens one full screen), and
/// the full species reference (badges, quick facts, "did you know" overview, habitat/diet/
/// behavior, and life stages) reused from the encyclopedia via
/// `SpeciesInfoSections`.
///
/// Still pending: the optional re-render-the-tank-scene toggle.
@Reducer
public struct GalleryEntryFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let record: GalleryRecord

        /// Index into `record.species.growthStages` for the sprite shown on
        /// the hero card. Driven by the slider beneath the hero so the user
        /// can scrub through the species's lifecycle without leaving the
        /// detail screen. Defaults to the terminal (mature) stage so the
        /// first paint matches the gallery cell the user just tapped from.
        /// Transient view state — not persisted, resets to mature whenever
        /// the screen is re-opened from a fresh `.init(record:)`.
        var stagePreviewIndex: Int

        /// This tank's memories in the order they were kept, matched by `tankID` when the entry
        /// is pushed.
        /// Frozen with the record: memories are made only while their tank runs. Empty draws no
        /// section.
        let memories: [TankMemory]

        /// Thumbnails by photo id, read on the entry's load; a card without one keeps its
        /// placeholder.
        var thumbnails: [UUID: Data] = [:]

        /// The full-screen viewer, opened by a memory's card; nil while it is down.
        var memoryViewer: MemoryViewerPresentation?

        /// The memory the viewer is showing, which a swipe moves.
        var viewedMemoryID: TankMemory.ID?

        /// Full-size photos by photo id, read the first time the viewer shows each one.
        var photos: [UUID: Data] = [:]

        /// Photos whose full-size file could not be read, so the viewer stops waiting for them.
        var unreadablePhotos: Set<UUID> = []

        /// Photos whose full-size file is only in iCloud, which could not be reached: the
        /// viewer says so under the thumbnail, and asks again each time the photo is shown.
        var offlinePhotos: Set<UUID> = []

        public init(record: GalleryRecord, memories: [TankMemory] = []) {
            self.record = record
            self.stagePreviewIndex = max(0, record.species.growthStages.count - 1)
            self.memories = memories.memories(ofTank: record.tankID)
        }
    }

    /// The full-screen memory viewer's presentation, keyed by the memory it opened on.
    public struct MemoryViewerPresentation: Hashable, Identifiable, Sendable {
        public let id: TankMemory.ID
    }

    /// No dismissal action. This screen is only ever pushed onto the gallery's
    /// navigation stack, so the system back chevron is its exit and nothing about
    /// leaving it reaches the reducer. A `dismissTapped` lived here once, wired to a
    /// close button that was never built, which left it and the
    /// `gallery_entry_dismissed` event it fired permanently unreachable. Re-add the
    /// pair together with a real close affordance, or not at all.
    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        /// The screen this entry was revealed to again, by a pop above it, so it
        /// re-reports what is on it.
        ///
        /// Nothing was pushed above an archived-creature entry when it shipped,
        /// which is why it went without one; the colour-morph entry is pushed
        /// from its own Varieties list, so popping one reveals this screen. The
        /// hosting stack announces the `$screen` - it is the only thing that can
        /// see what a pop revealed - and this re-reports the payload, which only
        /// this feature owns. Without it the two stop counting the same thing.
        case screenReappeared
        case shareTapped
        /// A row in the species reference's Varieties list. Carries the variant
        /// rather than its id so the stack above builds the entry without
        /// re-resolving the catalog - the row already held the value.
        case varietyTapped(CreatureVariant)
        /// A memory's thumbnail came back from the photo repository, or failed to.
        case thumbnailLoaded(photoID: UUID, Result<Data, Error>)
        /// A memory's card: the viewer opens on it, full screen.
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
        /// A variety row was tapped. Carries the species too, because the entry
        /// behind it is about a variety *of* something and the variant alone
        /// holds only an id. Identical to the species entry's own delegate, and
        /// the stack above handles both the same way - which is the point: the
        /// two screens draw the same rows, so tapping one has to land in the
        /// same place.
        case varietySelected(species: Species, variant: CreatureVariant)
    }

    @Dependency(\.journeyRepository) var journeyRepository
    @Dependency(\.sharingService)    var sharingService
    @Dependency(\.memoryPhotoRepository) var memoryPhotoRepository
    @Dependency(\.calendar)         var calendar
    @Dependency(\.healthKitService) var healthKitService

    /// The share card for `memoryID`, or `nil` when this tank does not hold it or none of its
    /// picture has been read yet.
    private func shareData(for memoryID: TankMemory.ID, state: State) -> MemoryShareData? {
        guard let memory = state.memories.first(where: { $0.id == memoryID }) else { return nil }
        let record = state.record
        return MemoryShareData.make(
            memory: memory,
            theme: record.theme,
            scene: journeyRepository.scene(
                journeyID: record.journeyID,
                theme: record.theme,
                progress: MemoryShareData.journeyProgress(species: record.species, stageIndex: memory.stageIndex)
            ),
            photos: state.photos,
            thumbnails: state.thumbnails
        )
    }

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

    /// `gallery_entry_viewed`'s payload, shared by the push report and the
    /// reveal one so the two can never describe the same screen differently.
    ///
    /// Journey and days-to-complete are the two things that differ between two
    /// raisings of the SAME species, which is exactly what this screen is
    /// browsing. Without them, revisits can only be grouped by creature - and
    /// every record of one species looks identical under that grouping.
    static func viewedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .galleryEntryViewed,
            properties: [
                .tankId:         .string(state.record.tankID.uuidString),
                .tankOrdinal:    .int(state.record.tankOrdinal),
                .speciesId:      .string(state.record.species.id),
                .theme:          .string(state.record.theme.analyticsName),
                .journeyId:      .string(state.record.journeyID),
                .daysToComplete: .int(state.record.daysToComplete),
            ]
        ))
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            // A swipe in the viewer reads the new page's photo, the first time it is shown.
            case .binding(\.viewedMemoryID):
                guard let memoryID = state.viewedMemoryID else { return .none }
                return loadPhoto(for: memoryID, state: state)

            case .binding:
                return .none

            // The memories' thumbnails, one after another off the main actor; a tank keeps one
            // per stage at most, so all of them at once is a handful.
            case .onLoad:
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

            case .screenReappeared:
                return .none

            case let .thumbnailLoaded(photoID, .success(data)):
                state.thumbnails[photoID] = data
                return .none

            // A missing or unreadable file keeps the card's placeholder.
            case .thumbnailLoaded(_, .failure):
                return .none

            case let .memoryTapped(memoryID):
                guard state.memories.contains(where: { $0.id == memoryID }) else { return .none }
                state.memoryViewer = MemoryViewerPresentation(id: memoryID)
                state.viewedMemoryID = memoryID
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

            // The viewer keeps drawing the thumbnail, or a photo glyph.
            case let .photoLoaded(photoID, .failure(error)):
                if (error as? MemoryPhotoError) == .needsConnection {
                    state.offlinePhotos.insert(photoID)
                } else {
                    state.unreadablePhotos.insert(photoID)
                }
                return .none

            case .shareTapped:
                // Share the stage the scrubber is currently on, so the card
                // matches what the user is looking at. Fire-and-forget — no
                // follow-up action.
                // The scrubber can sit mid-ladder, but the *water* is still the
                // one this tank finished in — the journey's terminal keyframe.
                // Stage and scene are independent axes of the card.
                let scene = journeyRepository.scene(
                    journeyID: state.record.journeyID,
                    theme: state.record.theme,
                    progress: 1
                )
                return .run { [record = state.record, stageIndex = state.stagePreviewIndex, sharingService, scene] _ in
                    await sharingService.share(
                        .creaturePortrait(record, stageIndex: stageIndex, scene: scene)
                    )
                }

            case let .varietyTapped(variant):
                return .send(.delegate(.varietySelected(
                    species: state.record.species,
                    variant: variant
                )))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [.screen(.galleryEntry), Self.viewedCommand(state: state)]

            // The track without the screen: the stack announces that itself.
            case .screenReappeared:
                return [Self.viewedCommand(state: state)]

            case .shareTapped:
                return [.track(.init(
                    id: .galleryShareTapped,
                    properties: [
                        .tankId:      .string(state.record.tankID.uuidString),
                        .speciesId:   .string(state.record.species.id),
                        .theme:       .string(state.record.theme.analyticsName),
                        .tankOrdinal: .int(state.record.tankOrdinal),
                        .journeyId:   .string(state.record.journeyID),
                    ]
                ))]

            // Same id the species entry fires, because it is the same tap on the
            // same row - the two screens draw one list and a breakdown of it
            // should not have to union two events. `$screen_name` already
            // separates them.
            case let .varietyTapped(variant):
                return [.track(.init(
                    id: .encyclopediaVarietyTapped,
                    properties: [
                        .speciesId: .string(state.record.species.id),
                        .theme:     .string(state.record.theme.analyticsName),
                        .variantId: .string(variant.id),
                    ]
                ))]

            case let .memoryTapped(memoryID):
                guard let memory = state.memories.first(where: { $0.id == memoryID }) else { return [] }
                return [.track(.memoryViewed(
                    memory,
                    species: state.record.species,
                    journeyID: state.record.journeyID,
                    source: .galleryEntry
                ))]

            // Mirrors the reducer's guard: a share that brings up no sheet reports nothing.
            case let .memoryShareTapped(memoryID):
                guard
                    let memory = state.memories.first(where: { $0.id == memoryID }),
                    MemoryShareData.canShare(memory, photos: state.photos, thumbnails: state.thumbnails)
                else { return [] }
                return [.track(.memoryShareTapped(
                    memory,
                    species: state.record.species,
                    journeyID: state.record.journeyID,
                    source: .galleryEntry
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct GalleryEntryView: View {

    @Bindable var store: StoreOf<GalleryEntryFeature>

    public init(store: StoreOf<GalleryEntryFeature>) {
        self.store = store
    }

    public var body: some View {
        // `.vertical` axis blocks horizontal panning at the gesture layer;
        // `containerRelativeFrame(.horizontal)` binds the content explicitly
        // to the scroll container's horizontal extent, so even if a child
        // (the hero sprite's `scaledToFit`, the Slider's appetite for width)
        // proposes more than offered, the column can't exceed the viewport.
        // The `.frame(maxWidth: .infinity)` clamps inside `GalleryEntryContent`
        // are belt-and-suspenders; this one is the real ceiling.
        ScrollView(.vertical) {
            GalleryEntryContent(
                record: store.record,
                stageIndex: $store.stagePreviewIndex,
                onVarietySelected: { store.send(.varietyTapped($0)) },
                memories: store.memories,
                thumbnails: store.thumbnails,
                onMemoryTapped: { store.send(.memoryTapped($0)) }
            )
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .containerRelativeFrame(.horizontal)
        }
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.GalleryEntry.root)
        .navigationTitle(Text(verbatim: store.record.creatureName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.send(.shareTapped)
                } label: {
                    Label {
                        Text("Gallery.Entry.Share", bundle: .module)
                    } icon: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                .accessibilityIdentifier(AccessibilityID.GalleryEntry.share)
            }
        }
        // A memory full size, from its card; a swipe moves through this tank's memories.
        .fullScreenCover(item: $store.memoryViewer) { _ in
            MemoryViewerView(
                tankStartedAt: store.record.startedAt,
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
    }
}

/// Inner content block extracted from `GalleryEntryView` so snapshot tests
/// can render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s lack of intrinsic height. Marked `internal` so
/// `@testable import Gallery` exposes it to the test target.
struct GalleryEntryContent: View {

    let record: GalleryRecord

    /// Index into `record.species.growthStages` for the sprite shown on the
    /// hero card. Driven by the slider beneath the hero. Snapshot tests pass
    /// `.constant(_)`; the live feature passes `$store.stagePreviewIndex`.
    @Binding var stageIndex: Int

    /// Passed straight through to `SpeciesInfoSections`; see there for why a
    /// closure and not a store. Defaulted so the snapshot suites, which render
    /// this view directly, keep their existing construction.
    var onVarietySelected: ((CreatureVariant) -> Void)? = nil

    /// This tank's memories in the order they were kept, and their thumbnails. Empty draws no section: an
    /// archived tank's memories are frozen, so a line on how to make one would point at a
    /// button this tank no longer has.
    var memories: [TankMemory] = []
    var thumbnails: [UUID: Data] = [:]
    var onMemoryTapped: (TankMemory.ID) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 24) {
            // The portrait and its caption are one unit, so they sit closer to
            // each other than to anything else on the page.
            VStack(alignment: .leading, spacing: 10) {
                hero
                speciesCaption
            }
            if record.species.growthStages.count > 1 {
                stageScrubber
            }
            statsGrid
            if !record.dailyEffort.isEmpty {
                TankBreakdownView(dailyEffort: record.dailyEffort)
            }
            if !memories.isEmpty {
                MemoriesSection(
                    tankStartedAt: record.startedAt,
                    memories: memories,
                    thumbnails: thumbnails,
                    onMemoryTapped: onMemoryTapped
                )
            }
            SpeciesInfoSections(
                species: record.species,
                variantID: record.variantID,
                onVarietySelected: onVarietySelected
            )
        }
        // Clamp the column to the parent's proposed width so the Slider's
        // and quick-facts row's natural "fill available" appetite can't
        // push the VStack wider than the ScrollView viewport (the symptom
        // is the whole screen drifting horizontally under a drag).
        .frame(maxWidth: .infinity)
    }

    private var hero: some View {
        ZStack {
            ThemeBackdrop(record.theme)
            creatureArt
                .accessibilityHidden(true)
        }
        // Width clamp before the height frame so the gradient + sprite
        // can't drift wider than the column. `scaledToFit()` on a
        // landscape sprite (clownfish, moray, gulper eel) otherwise
        // proposes its own natural width into the ZStack.
        .frame(maxWidth: .infinity)
        .frame(height: CreatureHeroArt.Metrics.heroCard.bandHeight)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            Text(verbatim: record.creatureName)
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
                .shadow(radius: 2)
                // Creature names are unbounded user input, and this overlay sits
                // outside the hero's `clipShape`, so an unconstrained one would
                // spill off the card rather than being cut. Two lines that
                // shrink to fit bound the height without ever truncating a name
                // the user chose.
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
    }

    /// What the creature *is*, beneath the card rather than on it.
    ///
    /// These two lines lived in the hero overlay alongside the given name, which
    /// stacked three sizes of white text over the artwork and left the card
    /// carrying both the pet name and the taxonomy. The card is the portrait, so
    /// it keeps the name it was given; the species belongs to the reference
    /// material below it - and on the page background it reads in normal
    /// semantic colours instead of white-on-whatever-the-sprite-is-doing.
    /// A morph frozen into this record takes the top line and demotes the
    /// species to the second, matching the creature detail. What was raised
    /// here was a Shubunkin, and the archive should say so.
    private var speciesCaption: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let variantID = record.variantID {
                CreatureVariant.displayNameText(id: variantID)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                // One `Text` built by interpolation rather than `+`, which
                // iOS 26 deprecates - and the separator is the catalog's, so
                // ja and both zh get their fullwidth interpunct instead of the
                // spaced middle dot that was hardcoded here.
                record.species
                    .nameWithScientificNameText(font: .subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                record.species.displayNameText
                    .font(.title3.weight(.semibold))
                    // Catalog-bounded (25 characters at the German longest), so
                    // both lines wrap freely. The fixedSize is the documented
                    // guard against a Text collapsing to one line and
                    // tail-truncating when its height proposal is ambiguous,
                    // which is how the offscreen snapshot path proposes.
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: record.species.scientificName)
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The lines read as one identity phrase ("Shubunkin, Goldfish ·
        // Carassius auratus").
        .accessibilityElement(children: .combine)
    }

    /// The sprite for the currently-scrubbed growth stage.
    ///
    /// `CreatureHeroArt` carries the width cap that keeps a long thin early
    /// stage centred at its own resolution instead of stretched across the card,
    /// and the SF Symbol fallback for a stage whose imageset hasn't shipped or a
    /// species with no stages at all.
    private var creatureArt: some View {
        CreatureHeroArt(
            species: record.species,
            stage: currentStage,
            variantID: record.variantID,
            metrics: .heroCard
        )
    }

    /// The clamped current stage. Out-of-range `stageIndex` (e.g. stale
    /// state from a future build) clamps to the nearest valid stage rather
    /// than crashing the detail view.
    private var currentStage: GrowthStage? {
        guard !record.species.growthStages.isEmpty else { return nil }
        let clamped = max(0, min(record.species.growthStages.count - 1, stageIndex))
        return record.species.growthStages[clamped]
    }

    /// Scrubber under the hero: stage caption ("Polyp · Stage 1 of 6") +
    /// horizontal slider over the integer stage indices. Lets the user
    /// step through the species's full lifecycle without leaving this
    /// screen. Hidden for single-stage species (no scrub axis to expose).
    private var stageScrubber: some View {
        let stages = record.species.growthStages
        let lastIndex = stages.count - 1
        let stage = currentStage ?? stages[0]

        // Stage names live in SharedUI's catalog (one term per stage, shared
        // across every species that uses it). Interpolated into the caption as
        // a `Text`, not a resolved `String`: both `NSLocalizedString` and
        // `String(localized:)` read the process language rather than the
        // environment locale, so the name would stay English inside a Japanese
        // render. The key reaches `LocalizedStringKey` as a variable, which
        // selects `init(_ value: String)` over the interpolation overload.
        let stageText = Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI)

        // SwiftUI's `Slider` takes a `Binding<Double>`; bridge to the
        // integer state so the source of truth stays a stage index and
        // the slider's `step: 1` snaps to whole stages.
        let doubleBinding = Binding<Double>(
            get: { Double(max(0, min(lastIndex, stageIndex))) },
            set: { stageIndex = Int($0.rounded()) }
        )

        return VStack(alignment: .leading, spacing: 8) {
            Text(
                "Gallery.Entry.Stages.Caption \(stageText) \(stageIndex + 1) \(stages.count)",
                bundle: .module
            )
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .accessibilityIdentifier(AccessibilityID.GalleryEntry.stageCaption)

            Slider(
                value: doubleBinding,
                in: 0...Double(lastIndex),
                step: 1
            ) {
                Text("Gallery.Entry.Stages.SliderLabel", bundle: .module)
            } minimumValueLabel: {
                Image(systemName: "circle.dotted")
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            } maximumValueLabel: {
                Image(systemName: "circle.fill")
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            // Without this, VoiceOver announces the slider as a bare percentage while scrubbing;
            // speak the stage instead ("Polyp · Stage 1 of 6"), matching the caption above.
            .accessibilityValue(Text(
                "Gallery.Entry.Stages.Caption \(stageText) \(stageIndex + 1) \(stages.count)",
                bundle: .module
            ))
            .accessibilityIdentifier(AccessibilityID.GalleryEntry.stageSlider)
        }
        .padding(.horizontal, 4)
    }

    private var statsGrid: some View {
        HStack(spacing: 12) {
            StatCell(
                value: String(record.daysToComplete),
                labelKey: "Gallery.Entry.Stats.Days"
            )
            StatCell(
                value: String(record.totalSteps),
                labelKey: "Gallery.Entry.Stats.Steps"
            )
        }
    }
}

private struct StatCell: View {
    let value: String
    let labelKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: value)
                .font(.title2.bold())
                .monospacedDigit()
            Text(labelKey, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        // Merge the value and its label into one element ("5, Days") — the number alone has no
        // meaning when read in isolation.
        .accessibilityElement(children: .combine)
    }
}
