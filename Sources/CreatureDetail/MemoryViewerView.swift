import ComposableArchitecture
import Models
import SharedUI
import SwiftUI

/// A memory full screen, over the creature detail sheet, opened from its card: the photo as
/// large as the screen allows, then the line, the stage and the day. A swipe sideways moves to
/// the tank's other memories in the order the creature grew, with page dots when there is more
/// than one. A memory kept without a photo shows its line large in the photo's place.
///
/// Always on black, as photos are viewed in Photos, whatever the appearance: the picture is
/// the subject, and a light page would frame it in glare. The full-size photo is read the
/// first time its page shows; the thumbnail stands in until then.
struct MemoryViewerView: View {

    @Bindable var store: StoreOf<CreatureDetailFeature>

    var body: some View {
        let memories = store.memories
        NavigationStack {
            TabView(selection: $store.viewedMemoryID) {
                ForEach(memories) { memory in
                    MemoryViewerPage(
                        species: store.tank.companionSpecies,
                        memory: memory,
                        photo: memory.photoID.flatMap { store.photos[$0] },
                        thumbnail: memory.photoID.flatMap { store.thumbnails[$0] },
                        photoUnreadable: memory.photoID.map { store.unreadablePhotos.contains($0) } ?? false
                    )
                    .tag(Optional(memory.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: memories.count > 1 ? .always : .never))
            .background(Color.black.ignoresSafeArea())
            .accessibilityIdentifier(AccessibilityID.CreatureDetail.memoryViewer)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        store.send(.memoryViewerCloseTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.CreatureDetail.memoryViewerClose)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .environment(\.colorScheme, .dark)
    }
}

/// One memory's page. `internal` and store-less, so the snapshot suite renders it directly.
struct MemoryViewerPage: View {

    let species: Species
    let memory: TankMemory
    /// The full-size photo, once read.
    let photo: Data?
    /// The card's thumbnail, standing in until the photo is read.
    let thumbnail: Data?
    /// Whether the full-size photo could not be read: the page stops waiting for it.
    var photoUnreadable: Bool = false

    var body: some View {
        VStack(spacing: 20) {
            picture
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            details
                .padding(.horizontal, 24)
                // Room for the page dots under it.
                .padding(.bottom, 44)
        }
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var picture: some View {
        if memory.photoID != nil {
            if let image = CreatureMemoriesSection.image(photo ?? thumbnail) {
                image
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(Text("CreatureDetail.Memories.Photo", bundle: .module))
            } else if photoUnreadable {
                Image(systemName: "photo")
                    .font(.system(size: 44, weight: .regular))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            } else {
                ProgressView()
                    .tint(.white)
            }
        } else if let caption = memory.caption {
            // A line kept without a photo is the memory itself: large, where the photo would be.
            VStack(spacing: 16) {
                Image(systemName: "quote.opening")
                    .font(.system(size: 36, weight: .regular))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(verbatim: caption)
                    .font(.title.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 32)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Under a photo the line leads; a line-only memory already shows it large above.
            if memory.photoID != nil, let caption = memory.caption {
                Text(verbatim: caption)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
            }
            Text(LocalizedStringKey(species.growthStage(at: memory.stageIndex).nameKey), bundle: .sharedUI)
                .font(.subheadline.weight(.semibold))
            Text(memory.createdAt, format: .dateTime.day().month(.wide).year())
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
