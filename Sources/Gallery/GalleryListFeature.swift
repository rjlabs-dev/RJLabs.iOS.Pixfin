import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import MemoryUI
import Models
import SharedUI
import SwiftUI
import TankBackground

/// Root of the Gallery tab - the species collection grid, its progress header,
/// and the "Browse all species" link - and, on its second segment, every tank's
/// memories.
///
/// **Two segments, one root.** A segmented control in the navigation bar switches
/// between Collection (the grid, the default) and Memories (`MemoryAlbum`: every
/// tank that kept a memory, newest first, the running tank first). The choice is
/// remembered per device (`@Shared(.gallerySegment)`), so the tab reopens on the
/// half the reader last looked at. The Memories half is read only: it reads
/// `@Shared(.tankMemories)` live, and the photos through `memoryPhotoRepository`,
/// each tank's thumbnails as its group comes on screen.
///
/// **A cell is a species, not a creature.** The grid is the bundled catalog
/// grouped by biome (32 species across five themes), joined against the user's
/// archived roster by `SpeciesCollection`. That inversion is the whole point:
/// a roster of what you raised cannot show you what is left to raise, so it has
/// no set to complete. Every species gets a slot from day one; raising one
/// fills it.
///
/// Read-only against `galleryRepository`: writes happen in Tank's archive flow
/// (which mutates `@Shared(.galleryRecords)` directly), never here. State holds
/// the snapshot the repo returned rather than tracking the shared slice live -
/// going through the repository keeps the feature decoupled from the storage
/// strategy and lets tests inject a fixed roster without seeding the App Group
/// container by hand.
///
/// **A snapshot needs invalidating, and for a while nothing did it.** The grid
/// loaded once and kept that roster for the life of the tab, so a creature
/// archived mid-session was missing from the grid and from every count
/// `gallery_viewed` reported until the app was relaunched - a device log showed
/// `records_count: 0` on every open after a tank had demonstrably archived. Two
/// things refresh it now, and they answer different risks: `AppFeature` forwards
/// the tank-completion delegate into `rosterRefreshRequested` so the roster is
/// already current by the time the user reaches this tab, and `tabReappeared` reloads
/// anyway so the grid converges on whatever the slice holds even if some future
/// writer never announces itself. The read is an in-memory `@Shared` fetch, so
/// the second one is close to free.
///
/// **`gallery_viewed` is reported from the resolved load rather than from the
/// arrival**, which is a related defect the refresh does not fix on its own -
/// see `loadResolved`.
///
/// **Nothing here is locked.** The grid used to lock the four paid biomes and
/// cap a free user's roster at three creatures, with a banner and a veil on the
/// aged-out rows. The hard paywall is the only paywall now: anyone who can see
/// this tab has every biome and every creature they raised, so every cell opens
/// and every row reads.
@Reducer
public struct GalleryListFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        var records: [GalleryRecord]
        /// The bundled species catalog - the grid's slots. Loaded synchronously
        /// on `.onLoad` (it is a pure in-memory read, no effect needed) and
        /// settable directly so snapshot fixtures can render a grid without
        /// running the reducer.
        var catalog: [Species]
        var stats: GalleryStats
        /// App-wide premium entitlement - written only by `SubscriptionService`
        /// implementations (purchase / restore / launch reconcile / renewal
        /// updates). Read for analytics only, where `is_premium` means the
        /// standing tier: nothing on this tab is gated on it.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        var isLoading: Bool

        /// Collection or Memories, as the reader last left it on this device. Written only by
        /// `segmentSelected`, so restoring it on load reports nothing.
        @Shared(.gallerySegment) var rememberedSegment: GallerySegment

        /// The segment on show. Read only, so the picker's binding can only send
        /// `segmentSelected` (`$store.segment.sending`), never write the shared value itself.
        var segment: GallerySegment { rememberedSegment }

        /// Every memory kept from every tank, read live: the Memories segment and each
        /// archived creature's entry show them. Read only, never written here.
        @Shared(.tankMemories) var tankMemories: [TankMemory]

        /// The running tank, for its memories' group: its live name and colour, and the place
        /// at the top of the list.
        @Shared(.currentTank) var currentTank: Tank?

        /// A tank is running, so the empty Memories segment's button opens its camera
        /// ("Add a memory") rather than only going to the tank.
        var hasRunningTank: Bool { currentTank.map { !$0.isCompleted } ?? false }

        /// Lifetime HealthKit steps, for the running tank's steps so far (less its start
        /// snapshot), which its header averages over its days. Shown only, never reported.
        @Shared(.currentLifetimeSteps) var currentLifetimeSteps: Int

        /// Thumbnails as HEIC data, by photo id, as they arrive. A card whose thumbnail has not
        /// arrived, or could not be read, keeps its placeholder.
        var thumbnails: [UUID: Data] = [:]

        /// Photo ids whose thumbnail has been asked for, so a group coming back on screen
        /// reads only what it has not read yet (a failed read included: the placeholder stays).
        var requestedThumbnails: Set<UUID> = []

        /// The full-screen viewer, opened by a card in the Memories segment.
        var memoryViewer: GalleryMemoryViewer?

        /// The memory the viewer is showing, which a swipe moves within its tank.
        var viewedMemoryID: TankMemory.ID?

        /// Full-size photos by photo id, read the first time the viewer shows each one.
        var photos: [UUID: Data] = [:]

        /// Photos whose full-size file could not be read, so the viewer stops waiting for them.
        var unreadablePhotos: Set<UUID> = []

        /// Photos whose full-size file is only in iCloud, which could not be reached: the
        /// viewer says so under the thumbnail, and asks again each time the photo is shown.
        var offlinePhotos: Set<UUID> = []

        public init() {
            self.records = []
            self.catalog = []
            self.stats = .zero
            self.isLoading = false
        }

        /// The grid: every catalog species, grouped by biome, with the records
        /// that filled it.
        var collection: SpeciesCollection {
            SpeciesCollection.make(catalog: catalog, records: records)
        }

        /// The screen the tab's root is showing: the grid or the memories.
        var rootScreen: AnalyticsScreen {
            segment == .memories ? .galleryMemories : .gallery
        }

        /// The Memories segment: every tank that kept a memory, the running one first, then the
        /// archived ones newest first, each in the order its memories were kept.
        var memoryAlbum: [MemoryTankGroup] {
            MemoryAlbum.make(
                memories: tankMemories,
                currentTank: currentTank,
                currentTankSteps: max(0, currentLifetimeSteps - (currentTank?.tankStartStepsSnapshot ?? 0)),
                records: records
            )
        }

        /// One tank's memories in the order they were kept: an archived creature's entry shows
        /// these.
        func memories(forTankID tankID: Tank.ID) -> [TankMemory] {
            tankMemories.memories(ofTank: tankID)
        }

        /// The group the viewer is in: its tank's memories are the pages a swipe moves through.
        var viewedGroup: MemoryTankGroup? {
            guard let viewer = memoryViewer else { return nil }
            return memoryAlbum.first { $0.id == viewer.tankID }
        }

        /// Newest-matured first, matching every other record ordering in the app.
        var sortedRecords: [GalleryRecord] {
            records.sorted { $0.completedAt > $1.completedAt }
        }

        /// The creatures the roster share card draws: every one the user has
        /// raised, newest first.
        var shareableRoster: [RosterShareCreature] {
            sortedRecords.map {
                RosterShareCreature(
                    id: $0.id,
                    name: $0.creatureName,
                    species: $0.species,
                    variantID: $0.variantID
                )
            }
        }

        /// Where a cell tap goes.
        enum SpeciesRoute: Equatable {
            case preview
            case roster
        }

        func route(for species: Species) -> SpeciesRoute {
            let records = collection.entry(forSpeciesID: species.id)?.records ?? []
            // Every collected species opens its roster, a raising of one
            // included. Skipping straight to the entry when there was exactly
            // one saved a tap and cost the grid its predictability: two cells
            // that look identical landed on different kinds of screen, and the
            // one that jumped straight through hid the header stating how many
            // times the species has been raised - the fact the roster exists to
            // report.
            return records.isEmpty ? .preview : .roster
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        /// The tab became visible again, so its view event re-fires alongside the screen.
        ///
        /// Without it `$screen` counts tab visits while this feature's `*_viewed` counts app
        /// launches, because `.onLoad` is `@State`-backed and a tab view is never destroyed.
        /// Two denominators for one tab is a trap; this makes them the same number.
        ///
        /// It reloads the roster too, so the counts it reports describe what is on the
        /// grid rather than what was on it when the tab first loaded.
        case tabReappeared
        /// Something outside this tab changed the archived roster - today only Tank's
        /// completion, forwarded by `AppFeature` - so reload it.
        ///
        /// Sent as an action rather than asked for through a `State` helper, matching the
        /// `tabReappeared` forward beside it in `AppFeature`: the nav stack's `gallery`
        /// state is internal to this module, so a parent cannot reach it, and nothing here
        /// needs a value from the caller anyway.
        ///
        /// Silent by design: nobody looked at anything, so there is no view to report.
        /// Its whole job is to land the new creature before the user reaches this tab,
        /// which is what makes `tabReappeared`'s own synchronous report accurate.
        case rosterRefreshRequested
        /// A load landed. `reportsView` says whether somebody was looking when it was
        /// asked for - true for an arrival on this tab, false for a background refresh.
        ///
        /// **The view event is reported from here rather than from the arrival, and the
        /// reason is that the arrival cannot see the roster.** The analytics closure runs
        /// before the base reducer, so `.onLoad` reported the counts the *previous* load
        /// left behind - zero on a cold open, for every user, whatever their gallery held.
        /// A device log caught it plainly: `records_count: 0` followed two events later by
        /// `gallery_species_tapped { raised_count: 6 }`, with the next report reading 54
        /// species.
        case loadResolved(records: [GalleryRecord], stats: GalleryStats, reportsView: Bool)
        /// One cell tap. The reducer resolves where it goes - the species preview
        /// or that species' roster - so the routing rule is unit-testable rather
        /// than living in the view.
        case speciesTapped(Species)
        case browseSpeciesTapped
        /// Share the whole roster as one card (the Gallery toolbar). Per-creature
        /// portraits are shared from a species roster row or the entry screen -
        /// a species cell can stand for several creatures, so it has no single
        /// portrait to offer.
        case shareRosterTapped

        /// The segmented control moved to a segment. The remembered choice the tab restores on
        /// load never comes through here, so it reports nothing.
        case segmentSelected(GallerySegment)
        /// A tank's group in the Memories segment came on screen: its thumbnails are read now,
        /// not before, since a reader may have dozens of tanks.
        case memoryTankAppeared(Tank.ID)
        /// A thumbnail came back from the photo repository, or failed to.
        case thumbnailLoaded(photoID: UUID, Result<Data, Error>)
        /// A memory's card in the Memories segment: the viewer opens on it, full screen.
        case memoryTapped(TankMemory.ID)
        /// The viewer's close button.
        case memoryViewerCloseTapped
        /// The viewer's Share: the memory on screen, as a share card.
        case memoryShareTapped(TankMemory.ID)
        /// A full-size photo came back from the photo repository, or failed to.
        case photoLoaded(photoID: UUID, Result<Data, Error>)
        /// The empty Memories segment's button: "Add a memory" while a tank runs (the tank's
        /// camera opens), else "Go to the tank".
        case addMemoryTapped
        case delegate(Delegate)
    }

    /// The full-screen memory viewer's presentation, keyed by the memory it opened on, with
    /// the tank whose memories a swipe moves through.
    public struct GalleryMemoryViewer: Equatable, Identifiable, Sendable {
        public let id: TankMemory.ID
        let tankID: Tank.ID
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// Collected: the roster of every creature raised of this species,
        /// however many that is.
        case openSpeciesRoster(Species)
        /// None yet: the species page, framed as something to go and raise.
        case openSpeciesPreview(Species)
        case openEncyclopedia
        /// The reader asked to add a memory (the empty Memories segment's button). The camera
        /// belongs to the tank and the Gallery cannot switch tabs, so this rides up to whoever
        /// owns them, which opens the camera on a running tank and otherwise only shows the tank.
        case addMemoryRequested
    }

    @Dependency(\.galleryRepository)      var galleryRepository
    @Dependency(\.galleryStatsRepository) var galleryStatsRepository
    @Dependency(\.speciesRepository)      var speciesRepository
    @Dependency(\.sharingService)         var sharingService
    @Dependency(\.memoryPhotoRepository)  var memoryPhotoRepository
    @Dependency(\.journeyRepository)      var journeyRepository
    @Dependency(\.calendar)               var calendar
    @Dependency(\.healthKitService)       var healthKitService

    /// The share card for `memoryID`, or `nil` when it is in no group of the album or none of
    /// its picture has been read yet.
    private func shareData(for memoryID: TankMemory.ID, state: State) -> MemoryShareData? {
        guard
            let memory = state.tankMemories.first(where: { $0.id == memoryID }),
            let group = state.memoryAlbum.first(where: { $0.id == memory.tankID })
        else { return nil }
        return MemoryShareData.make(
            memory: memory,
            theme: group.species.theme,
            scene: journeyRepository.scene(
                journeyID: group.journeyID,
                theme: group.species.theme,
                progress: MemoryShareData.journeyProgress(species: group.species, stageIndex: memory.stageIndex)
            ),
            photos: state.photos,
            thumbnails: state.thumbnails
        )
    }

    /// Reads the thumbnails of `photoIDs` one after another, off the main actor; the cards
    /// draw as they arrive.
    private func loadThumbnails(_ photoIDs: [UUID]) -> Effect<Action> {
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
    }

    /// Reads the full-size photo of `memoryID`, unless it has none or it is read already.
    private func loadPhoto(for memoryID: TankMemory.ID, state: State) -> Effect<Action> {
        guard
            let photoID = state.tankMemories.first(where: { $0.id == memoryID })?.photoID,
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

    /// What revealing the tab's root on `segment` reports: its screen always, plus
    /// `gallery_viewed` when that is the grid. The Memories segment has a screen and no view event of its
    /// own. Shared by a segment switch, a pop, a sheet closing and a tab return, so none of them
    /// can describe the same reveal differently.
    ///
    /// The segment is passed in rather than read off `state` so a segment switch, whose
    /// analytics run before the base reducer writes it, can describe the one it lands on
    /// without copying the state and swapping its `@Shared` (whose projected value is set
    /// through the reference, which would reach the store's own state).
    static func rootRevealCommands(segment: GallerySegment, state: State) -> [AnalyticsCommand] {
        switch segment {
        case .collection:
            return [
                .screen(.gallery),
                .track(.init(id: .galleryViewed, properties: viewedProperties(state: state))),
            ]
        case .memories:
            return [.screen(.galleryMemories)]
        }
    }

    /// Pull the roster and the lifetime stats. Shared by the first load and every
    /// refresh so the two can never read different sources.
    private func reloadEffect(reportsView: Bool) -> Effect<Action> {
        .run { [galleryRepository, galleryStatsRepository] send in
            async let records = galleryRepository.records()
            async let stats = galleryStatsRepository.loadStats()
            await send(.loadResolved(records: records, stats: stats, reportsView: reportsView))
        }
    }

    /// `gallery_viewed`'s payload, shared by every route onto the grid - a load resolving,
    /// a pop to the root, a sheet closing over it - so none of them can describe the same
    /// screen differently.
    static func viewedProperties(state: State) -> [AnalyticsParameterId: AnalyticsValue] {
        [
            .recordsCount:     .int(state.sortedRecords.count),
            .speciesCollected: .int(state.collection.speciesCollected),
            .isPremium:        .bool(state.entitlement.isPremium),
        ]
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

            case let .segmentSelected(segment):
                guard segment != state.segment else { return .none }
                state.$rememberedSegment.withLock { $0 = segment }
                return .none

            case let .memoryTankAppeared(tankID):
                let photoIDs = state.memories(forTankID: tankID)
                    .map(\.photoID)
                    .filter { !state.requestedThumbnails.contains($0) }
                state.requestedThumbnails.formUnion(photoIDs)
                return loadThumbnails(photoIDs)

            case let .thumbnailLoaded(photoID, .success(data)):
                state.thumbnails[photoID] = data
                return .none

            // A missing or unreadable file keeps the card's placeholder: the memory and its line
            // are still there.
            case .thumbnailLoaded(_, .failure):
                return .none

            case let .memoryTapped(memoryID):
                guard let memory = state.tankMemories.first(where: { $0.id == memoryID }),
                      state.memoryAlbum.contains(where: { $0.id == memory.tankID })
                else { return .none }
                state.memoryViewer = GalleryMemoryViewer(id: memoryID, tankID: memory.tankID)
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

            // Both reload, and neither flips `isLoading`: the grid already has a
            // roster to draw, so a spinner over it would be a flash of nothing
            // in exchange for no information.
            //
            // Only one of them owes a view event. A tab return is somebody arriving; a
            // roster refresh is Tank telling this feature the archive changed under it,
            // with nobody on this tab at all.
            case .tabReappeared:
                return reloadEffect(reportsView: true)

            case .rosterRefreshRequested:
                return reloadEffect(reportsView: false)

            case .onLoad:
                state.isLoading = true
                // The catalog is a bundled in-memory read, so it lands
                // synchronously and the grid draws its slots on the first frame
                // even while the roster is still resolving.
                state.catalog = speciesRepository.allSpecies()
                return reloadEffect(reportsView: true)

            case let .loadResolved(records, stats, _):
                state.records = records
                state.stats = stats
                state.isLoading = false
                return .none

            case let .speciesTapped(species):
                switch state.route(for: species) {
                case .preview:
                    return .send(.delegate(.openSpeciesPreview(species)))
                case .roster:
                    return .send(.delegate(.openSpeciesRoster(species)))
                }

            case .browseSpeciesTapped:
                return .send(.delegate(.openEncyclopedia))

            case .addMemoryTapped:
                return .send(.delegate(.addMemoryRequested))

            case .shareRosterTapped:
                // Nothing to show off yet - an empty roster card would just be
                // a big "0", so the toolbar button is hidden in that state and
                // this is a defensive no-op.
                let roster = state.shareableRoster
                guard !roster.isEmpty else { return .none }
                return .run { [sharingService, total = roster.count] _ in
                    await sharingService.share(.creatureRoster(creatures: roster, total: total))
                }

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            // The screen only, the remembered segment's. The view event follows from
            // `loadResolved`, once there is a roster to describe - see the note on that action.
            case .onLoad:
                return [.screen(state.rootScreen)]

            // The settled report, built from the payload rather than from `state`: this
            // closure runs before the base reducer, so the records it is about to seat are
            // in the action and nowhere else yet.
            // Only while the grid is what the root shows: the Memories segment has no view
            // event, and its screen was announced with the arrival.
            case let .loadResolved(records, _, reportsView):
                guard reportsView, state.segment == .collection else { return [] }
                var settled = state
                settled.records = records
                return [.track(.init(id: .galleryViewed, properties: Self.viewedProperties(state: settled)))]

            case let .speciesTapped(species):
                let raised = state.collection.entry(forSpeciesID: species.id)?.raisedCount ?? 0
                return [.track(.init(
                    id: .gallerySpeciesTapped,
                    properties: [
                        .speciesId:   .string(species.id),
                        .theme:       .string(species.theme.analyticsName),
                        .isCollected: .bool(raised > 0),
                        .raisedCount: .int(raised),
                    ]
                ))]

            case .browseSpeciesTapped:
                return [.track(.init(id: .galleryBrowseSpeciesTapped))]

            // Pre-base: reports the segment it lands on, and reveals it the way a pop or a tab
            // return would. Mirrors the reducer's guard, so a tap on the segment already showing
            // reports nothing.
            case let .segmentSelected(segment):
                guard segment != state.segment else { return [] }
                return [.track(.init(
                    id: .gallerySegmentSelected,
                    properties: [.segment: .string(segment.rawValue)]
                ))] + Self.rootRevealCommands(segment: segment, state: state)

            case let .memoryTapped(memoryID):
                guard let memory = state.tankMemories.first(where: { $0.id == memoryID }),
                      let group = state.memoryAlbum.first(where: { $0.id == memory.tankID })
                else { return [] }
                return [.track(.memoryViewed(
                    memory,
                    species: group.species,
                    journeyID: group.journeyID,
                    source: .gallery
                ))]

            // Mirrors the reducer's guard: a share that brings up no sheet reports nothing.
            case let .memoryShareTapped(memoryID):
                guard
                    let memory = state.tankMemories.first(where: { $0.id == memoryID }),
                    let group = state.memoryAlbum.first(where: { $0.id == memory.tankID }),
                    MemoryShareData.canShare(memory, photos: state.photos, thumbnails: state.thumbnails)
                else { return [] }
                return [.track(.memoryShareTapped(
                    memory,
                    species: group.species,
                    journeyID: group.journeyID,
                    source: .gallery
                ))]

            case .shareRosterTapped:
                let roster = state.shareableRoster
                guard !roster.isEmpty else { return [] }
                return [.track(.init(
                    id: .galleryRosterShareTapped,
                    properties: [
                        .creatureCount: .int(roster.count),
                        .isPremium:     .bool(state.entitlement.isPremium),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct GalleryListView: View {

    @Bindable var store: StoreOf<GalleryListFeature>

    /// Set only by the snapshot suite, so the running tank's day and average don't move with
    /// the clock; the live tab counts to the moment it draws.
    @Environment(\.galleryMemoriesNow) private var pinnedNow

    public init(store: StoreOf<GalleryListFeature>) {
        self.store = store
    }

    private var memoriesContent: some View {
        GalleryMemoriesContent(
            album: store.memoryAlbum,
            thumbnails: store.thumbnails,
            now: pinnedNow ?? Date(),
            onTankAppeared: { store.send(.memoryTankAppeared($0)) },
            onMemoryTapped: { store.send(.memoryTapped($0)) },
            canAddMemory: store.hasRunningTank,
            onAddMemoryTapped: { store.send(.addMemoryTapped) }
        )
        .padding(.horizontal, 20)
    }

    public var body: some View {
        Group {
            switch store.segment {
            case .collection:
                ScrollView {
                    GalleryListContent(store: store)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 24)
                }
                .accessibilityIdentifier(AccessibilityID.Gallery.root)
            case .memories:
                ScrollView {
                    if store.memoryAlbum.isEmpty {
                        // Nothing kept yet: the line and its button sit in the middle of the
                        // page (between the bar and the tab bar), not at its top.
                        memoriesContent
                            .containerRelativeFrame(.vertical)
                    } else {
                        memoriesContent
                            .padding(.vertical, 24)
                    }
                }
                .accessibilityIdentifier(AccessibilityID.Gallery.memoriesRoot)
            }
        }
        // Ambient "Open Water" backdrop behind both segments. Mounted outside the
        // ScrollViews (not on the content) so it fills the viewport and stays put
        // while the grid or the memories scroll over it, and does not restart when
        // the segment changes. `sceneOverlayBackdrop(brightInLightMode:)` is applied
        // outermost so both the scrolling content AND the navigation bar read the
        // same brightness signal - dark chrome in Light mode over the bright scene,
        // white in Dark mode over the deep scene.
        .background {
            GalleryBackground()
                .ignoresSafeArea()
        }
        // The title stays for what it names elsewhere (the back button of a pushed
        // roster, the tab's accessibility), but the bar shows the segmented control on
        // its leading edge instead, inline and with no title drawn: a large "Gallery"
        // above the control would stack two rows of chrome over the water before any
        // content, and the segment names already say what the screen is showing.
        .navigationTitle(Text("Gallery.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Leading, not principal: a centred control re-centres whenever the trailing
            // group changes width, and Share leaves it on Memories, so the control jumped
            // sideways on every switch. Pinned to the leading edge it never moves.
            ToolbarItem(placement: .topBarLeading) {
                Picker(
                    selection: $store.segment.sending(\.segmentSelected)
                ) {
                    Text("Gallery.Segment.Collection", bundle: .module)
                        .tag(GallerySegment.collection)
                    Text("Gallery.Segment.Memories", bundle: .module)
                        .tag(GallerySegment.memories)
                } label: {
                    Text("Gallery.Segment.Label", bundle: .module)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .accessibilityIdentifier(AccessibilityID.Gallery.segmentPicker)
            }
            // A bar item on an edge gets its own glass capsule, and the segmented control
            // draws its own glass track, so the two stacked into a doubled outline. The
            // control's track is the only background it needs.
            .sharedBackgroundVisibility(.hidden)

            // An empty principal item, so the inline title is not drawn in the middle of
            // the bar beside the control (see the title's note above).
            ToolbarItem(placement: .principal) {
                Color.clear
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }

            // Share the whole roster as one card, leading the trailing group so the
            // encyclopedia holds the edge on both segments. Hidden on an empty gallery -
            // "0 creatures raised" is not a post, and an affordance that renders
            // nothing is worse than no affordance - and on the Memories segment, where
            // the roster card is not what the screen shows (a memory is shared from its
            // viewer).
            if store.segment == .collection, !store.sortedRecords.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.send(.shareRosterTapped)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Text("Gallery.CTA.ShareRoster", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Gallery.shareRoster)
                }

                // Adjacent toolbar items share one glass background, which drew
                // these two as a single capsule with two glyphs in it - they read
                // as one control. The spacer splits the group so each gets its
                // own, which is what says they go to different places. It lives
                // inside this branch so a hidden share button doesn't leave a gap
                // before the lone encyclopedia button.
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }

            // The encyclopedia, on the trailing edge. It used to be a row beneath the
            // grid, which put it under 32 cells and five section headers - a
            // destination the user had to scroll past everything to find, on a screen
            // whose whole job is browsing.
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.send(.browseSpeciesTapped)
                } label: {
                    Image(systemName: "books.vertical")
                }
                .accessibilityLabel(Text("Gallery.BrowseAllSpecies.Title", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Gallery.browseAllSpecies)
            }
        }
        .sceneOverlayNavigationBarStyle()
        .sceneOverlayBackdrop(brightInLightMode: true)
        // A memory full size, from its card in the Memories segment; a swipe stays within its
        // tank.
        .fullScreenCover(item: $store.memoryViewer) { _ in
            if let group = store.viewedGroup {
                MemoryViewerView(
                    tankStartedAt: group.startedAt,
                    memories: group.memories,
                    selection: $store.viewedMemoryID,
                    photos: store.photos,
                    thumbnails: store.thumbnails,
                    unreadablePhotos: store.unreadablePhotos,
                    offlinePhotos: store.offlinePhotos,
                    onShare: { store.send(.memoryShareTapped($0)) },
                    onClose: { store.send(.memoryViewerCloseTapped) }
                )
            }
        }
        .onLoad { store.send(.onLoad) }
    }
}

/// The full vertical content stack of the gallery - extracted from
/// `GalleryListView` so snapshot tests can render it via
/// `.image(layout: .sizeThatFits)` without `ScrollView`'s lack of intrinsic
/// content size getting in the way. Marked `internal` so
/// `@testable import Gallery` exposes it to the test target.
struct GalleryListContent: View {

    @Bindable var store: StoreOf<GalleryListFeature>

    var body: some View {
        let collection = store.collection

        return VStack(spacing: 24) {
            GalleryHeaderView(
                collection: collection,
                creaturesRaised: store.sortedRecords.count,
                daysActive: store.stats.daysActiveCount
            )

            // The grid is never empty now - it always draws all 32 slots - so
            // the first-run copy is a line above it rather than a replacement
            // for it.
            if collection.hasNoCreatures {
                GalleryEmptyStateView()
                    .accessibilityIdentifier(AccessibilityID.Gallery.emptyState)
            }

            ForEach(collection.sections) { section in
                GallerySectionView(
                    section: section,
                    onSpeciesTap: { store.send(.speciesTapped($0)) }
                )
            }

        }
    }
}

// MARK: - Background

/// The Gallery tab's ambient "Open Water" backdrop - a theme-neutral ocean-blue
/// water column (calm rising bubbles + a soft downwelling light shaft) that
/// follows system luminance: pale sunlit blue in Light so dark captions read,
/// deep ocean navy in Dark so white captions read.
///
/// Deliberately none of the seventeen journeys, and distinct from the empty-tank
/// "Still Water" scene. The gallery holds species from every theme and each cell
/// already carries its own biome tint, so the backdrop belongs to no single
/// biome - a clean neutral blue lets the theme-tinted cells sit on top without
/// competing, and only breathes through the grid gaps + behind the glass pills.
///
/// Store-less and render-only. Its bubbles are drawn at the standard density
/// and pace every journey uses; Reduce Motion thins them inside
/// `TankBackgroundView`. Because it observes `accessibilityReduceMotion` in the
/// view and mutates no reducer state, there's no unit/snapshot surface for the
/// motion path - verify it manually with Reduce Motion toggled.
struct GalleryBackground: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Open Water's stops (Light + Dark variants in SharedUI's asset catalog), its
        // calm rising bubbles at the standard density and pace, and its soft light
        // shaft, from the one definition the App Store backgrounds read too.
        let scene = AmbientScene.openWater
        return TankBackgroundView(
            palette: scene.palette,
            particle: scene.particle,
            lightRays: scene.lightRays,
            reduceMotion: reduceMotion
        )
    }
}
