import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// What a completed tank shares when it kept memories: a sheet that pages through a card for
/// each memory, in the order they were kept, and the creature's portrait card last, with one
/// Share button under them for the card on screen.
///
/// The completed tank opens it from its Share (the circle, or the buddy's share offer) only when
/// the tank kept at least one memory; with none, that Share hands the portrait straight to the
/// share sheet as it always did. Each page draws the very card that would be posted
/// (`ShareCardView`), so what the reader picks is what goes out:
/// - **A memory** draws its picture (the full-size photo once read, read as its page is first
///   shown, else the thumbnail) under the steps walked that day, read from Health as the sheet
///   opens, on the water the creature swam in that day. Share waits while neither picture has
///   been read (`MemoryShareData.canShare`).
/// - **The portrait** draws the grown creature on the journey's last water.
///
/// The sheet stays up after a share, so another card can follow. Talks to the tank only through
/// `delegate(.closed)`.
@Reducer
public struct CompletionShareFeature {

    public init() {}

    /// One page of the picker.
    public enum Card: Hashable, Sendable {
        case memory(TankMemory.ID)
        case portrait
    }

    @ObservableState
    public struct State: Equatable {
        /// The completed tank, as archived.
        let record: GalleryRecord
        /// The tank's memories in the order they were kept. Frozen with the tank.
        let memories: [TankMemory]
        /// The journey's last water, for the portrait: resolved by the tank, as for its
        /// straight-to-the-sheet share.
        let portraitScene: JourneyScene?
        /// The card on screen. `nil` reads as the first.
        var selection: Card?
        /// Each memory's water on the day it was kept, resolved as the sheet opens.
        var memoryScenes: [TankMemory.ID: JourneyScene] = [:]
        /// The memories' thumbnails as HEIC data, by photo id, as they load.
        var thumbnails: [UUID: Data] = [:]
        /// Full-size photos as HEIC data, by photo id, read when each memory's page is first
        /// shown. Until one arrives its card draws the thumbnail.
        var photos: [UUID: Data] = [:]
        /// The steps walked on each memory's day, once read: a key with `nil` is a day Health
        /// had none for, and its card leaves the steps out.
        var steps: [TankMemory.ID: Int?] = [:]

        public init(record: GalleryRecord, memories: [TankMemory], portraitScene: JourneyScene?) {
            self.record = record
            self.memories = memories
            self.portraitScene = portraitScene
            self.selection = memories.first.map { .memory($0.id) } ?? .portrait
        }

        /// The pages, memories first and the portrait last.
        var cards: [Card] {
            memories.map { .memory($0.id) } + [.portrait]
        }

        var selectedCard: Card {
            selection ?? cards[0]
        }

        func memory(_ id: TankMemory.ID) -> TankMemory? {
            memories.first { $0.id == id }
        }

        /// The card `card` posts as, or `nil` for a memory whose picture has not been read yet.
        func shareContent(for card: Card) -> ShareContent? {
            switch card {
            case .portrait:
                let matureIndex = max(0, record.species.growthStages.count - 1)
                return .creaturePortrait(record, stageIndex: matureIndex, scene: portraitScene)
            case let .memory(id):
                guard
                    let memory = memory(id),
                    var data = MemoryShareData.make(
                        memory: memory,
                        theme: record.theme,
                        scene: memoryScenes[id],
                        photos: photos,
                        thumbnails: thumbnails
                    )
                else { return nil }
                data.steps = steps[id] ?? nil
                return .memory(data)
            }
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case thumbnailLoaded(photoID: UUID, Result<Data, Error>)
        case photoLoaded(photoID: UUID, Result<Data, Error>)
        case stepsLoaded(TankMemory.ID, Int?)
        /// Share, under the pages: the card on screen to the share sheet.
        case shareTapped
        case closeTapped
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable, Sendable {
            /// The close button: the tank takes the sheet down.
            case closed
        }
    }

    @Dependency(\.memoryPhotoRepository) var memoryPhotoRepository
    @Dependency(\.journeyRepository) var journeyRepository
    @Dependency(\.sharingService) var sharingService
    @Dependency(\.healthKitService) var healthKitService
    @Dependency(\.calendar) var calendar

    /// Reads the full-size photo of `card`'s memory, unless it is the portrait or read already.
    private func loadPhoto(for card: Card, state: State) -> Effect<Action> {
        guard
            case let .memory(id) = card,
            let photoID = state.memory(id)?.photoID,
            state.photos[photoID] == nil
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

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            // Each memory's water, then, read one by one off the main actor: the thumbnails
            // (local, so the cards draw at once), each day's steps, and last the card on
            // screen's full-size photo, which may have to come down from iCloud.
            case .onLoad:
                let species = state.record.species
                for memory in state.memories {
                    state.memoryScenes[memory.id] = journeyRepository.scene(
                        journeyID: state.record.journeyID,
                        theme: state.record.theme,
                        progress: MemoryShareData.journeyProgress(species: species, stageIndex: memory.stageIndex)
                    )
                }
                let memories = state.memories
                let reads: Effect<Action> = .run { [memoryPhotoRepository, healthKitService, calendar] send in
                    for memory in memories {
                        do {
                            let data = try await memoryPhotoRepository.loadThumbnail(id: memory.photoID)
                            await send(.thumbnailLoaded(photoID: memory.photoID, .success(data)))
                        } catch {
                            await send(.thumbnailLoaded(photoID: memory.photoID, .failure(error)))
                        }
                    }
                    for memory in memories {
                        let steps = await healthKitService.steps(onDayOf: memory.createdAt, calendar: calendar)
                        await send(.stepsLoaded(memory.id, steps))
                    }
                }
                return .concatenate(reads, loadPhoto(for: state.selectedCard, state: state))

            case let .thumbnailLoaded(photoID, .success(data)):
                state.thumbnails[photoID] = data
                return .none

            // A missing or unreadable file leaves the card waiting on its full-size photo.
            case .thumbnailLoaded(_, .failure):
                return .none

            case let .photoLoaded(photoID, .success(data)):
                state.photos[photoID] = data
                return .none

            // The card keeps drawing the thumbnail.
            case .photoLoaded(_, .failure):
                return .none

            case let .stepsLoaded(memoryID, steps):
                state.steps[memoryID] = .some(steps)
                return .none

            // A swipe to another memory reads its photo, the first time it is shown.
            case .binding(\.selection):
                return loadPhoto(for: state.selectedCard, state: state)

            case .binding:
                return .none

            // The card on screen, as drawn. A memory whose steps are still being read reads
            // them now, so the post never lacks a number its preview was about to show.
            case .shareTapped:
                let card = state.selectedCard
                guard let content = state.shareContent(for: card) else { return .none }
                if case let .memory(id) = card, state.steps[id] == nil, case let .memory(unread) = content {
                    return .run { [sharingService, healthKitService, calendar] _ in
                        var data = unread
                        data.steps = await healthKitService.steps(onDayOf: data.date, calendar: calendar)
                        await sharingService.share(.memory(data))
                    }
                }
                return .run { [sharingService] _ in
                    await sharingService.share(content)
                }

            case .closeTapped:
                return .send(.delegate(.closed))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            // Mirrors the reducer's guard: a share that brings up no sheet reports nothing. The
            // portrait reports as the tank's own Share does without memories; a memory as the
            // viewers' Share does, from its own source.
            case .shareTapped:
                let card = state.selectedCard
                guard state.shareContent(for: card) != nil else { return [] }
                switch card {
                case .portrait:
                    return [.track(.tankCompletionShare(.tankCompletionShareTapped, record: state.record))]
                case let .memory(id):
                    guard let memory = state.memory(id) else { return [] }
                    return [.track(.memoryShareTapped(
                        memory,
                        species: state.record.species,
                        journeyID: state.record.journeyID,
                        source: .completedTank
                    ))]
                }
            default:
                return []
            }
        }
    }
}

// MARK: - View

/// The sheet: the card on screen's title and line, the cards paging sideways with the next one
/// peeking in, the page dots, and Share pinned under them.
public struct CompletionShareView: View {

    @Bindable var store: StoreOf<CompletionShareFeature>

    public init(store: StoreOf<CompletionShareFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                carousel
                    .frame(maxHeight: .infinity)
                PageDots(count: store.cards.count, selected: store.cards.firstIndex(of: store.selectedCard) ?? 0)
                    .padding(.bottom, 20)
                shareButton
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.CompletionShare.root)
            .navigationTitle(Text("CompletionShare.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.CompletionShare.close)
                }
            }
        }
        .onLoad { store.send(.onLoad) }
    }

    /// The card on screen's title (the memory's date, or the creature's name) and its line.
    private var header: some View {
        VStack(spacing: 8) {
            switch store.selectedCard {
            case let .memory(id):
                if let memory = store.state.memory(id) {
                    Text(memory.createdAt, format: .dateTime.month(.wide).day())
                        .font(.largeTitle.bold())
                    Text("CompletionShare.Memory.Subtitle \(store.record.creatureName)", bundle: .module)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            case .portrait:
                Text(verbatim: store.record.creatureName)
                    .font(.largeTitle.bold())
                Text("CompletionShare.Portrait.Subtitle", bundle: .module)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var carousel: some View {
        GeometryReader { proxy in
            let cardSize = Self.cardSize(fitting: proxy.size)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 16) {
                    ForEach(Array(store.cards.enumerated()), id: \.element) { index, card in
                        CardPreview(content: store.state.shareContent(for: card), size: cardSize)
                            .frame(width: cardSize.width, height: proxy.size.height)
                            .contentShape(.rect)
                            .onTapGesture {
                                withAnimation { store.selection = card }
                            }
                            .accessibilityElement()
                            .accessibilityLabel(Text("CompletionShare.Card \(index + 1) \(store.cards.count)", bundle: .module))
                            .accessibilityAddTraits(card == store.selectedCard ? .isSelected : [])
                            .accessibilityIdentifier(AccessibilityID.CompletionShare.card)
                            .id(card)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $store.selection, anchor: .center)
            .contentMargins(.horizontal, max(0, (proxy.size.width - cardSize.width) / 2), for: .scrollContent)
        }
    }

    /// A 4:5 card as big as fits with room for the neighbours to peek in at the sides.
    private static func cardSize(fitting size: CGSize) -> CGSize {
        let authored = ShareCardFormat.feed.size
        let maxWidth = max(0, size.width - 88)
        let maxHeight = max(0, size.height - 32)
        let scale = min(maxWidth / authored.width, maxHeight / authored.height)
        return CGSize(width: authored.width * scale, height: authored.height * scale)
    }

    private var shareButton: some View {
        Button {
            store.send(.shareTapped)
        } label: {
            Label {
                Text("CompletionShare.Share", bundle: .module)
            } icon: {
                Image(systemName: "square.and.arrow.up")
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .contentShape(.capsule)
        }
        .glassProminentButtonStyle()
        .disabled(store.state.shareContent(for: store.selectedCard) == nil)
        .accessibilityIdentifier(AccessibilityID.CompletionShare.share)
    }
}

/// One card drawn at its authored size and scaled down to `size`, with the rounded corners and
/// lift of a thing to pick up. A memory whose picture has not been read yet is a plain tile.
private struct CardPreview: View {

    let content: ShareContent?
    let size: CGSize

    var body: some View {
        let authored = ShareCardFormat.feed.size
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Group {
            if let content {
                ShareCardView(content: content, format: .feed)
                    .frame(width: authored.width, height: authored.height)
                    .scaleEffect(size.width / authored.width, anchor: .topLeading)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
            } else {
                Color(.secondarySystemBackground)
                    .overlay { ProgressView() }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
        .accessibilityHidden(true)
    }
}

/// The page dots under the cards: the card on screen's filled, the rest faint.
private struct PageDots: View {

    let count: Int
    let selected: Int

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == selected ? Color.primary : Color.secondary.opacity(0.4))
                    .frame(width: 8, height: 8)
            }
        }
        .animation(.default, value: selected)
        .accessibilityHidden(true)
    }
}
