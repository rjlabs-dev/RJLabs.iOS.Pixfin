import Models
import SharedUI
import SwiftUI

/// A tank's memories full screen, opened from a card: the photo as large as the screen allows,
/// then the line, which day of the tank it was ("Day 12") and the date. A swipe sideways moves
/// between the memories handed in (one tank's, in the order they were kept), with page dots when
/// there is more than one. A memory kept without a photo (only one from before 2026-11-24, when a
/// photo became required) shows its line large in the photo's place. It is opened only from a screen that names the creature, so it does not again.
///
/// Always on black, as photos are viewed in Photos, whatever the appearance: the picture is the
/// subject, and a light page would frame it in glare.
///
/// Store-less, so every surface that presents it (the creature detail sheet, the Gallery's
/// Memories segment, an archived creature's Gallery entry) keeps its own state: `selection` is
/// the memory on screen, which a swipe moves; the presenter reads each full-size photo the first
/// time its page shows (`photos`), the thumbnail standing in until then, and lists those that
/// could not be read (`unreadablePhotos`) so their page stops waiting, and those that are only
/// in iCloud, out of reach for now (`offlinePhotos`), so their page says so under the thumbnail.
public struct MemoryViewerView: View {

    let tankStartedAt: Date
    let memories: [TankMemory]
    @Binding var selection: TankMemory.ID?
    let photos: [UUID: Data]
    let thumbnails: [UUID: Data]
    let unreadablePhotos: Set<UUID>
    let offlinePhotos: Set<UUID>
    let onClose: () -> Void

    public init(
        tankStartedAt: Date,
        memories: [TankMemory],
        selection: Binding<TankMemory.ID?>,
        photos: [UUID: Data],
        thumbnails: [UUID: Data],
        unreadablePhotos: Set<UUID>,
        offlinePhotos: Set<UUID> = [],
        onClose: @escaping () -> Void
    ) {
        self.tankStartedAt = tankStartedAt
        self.memories = memories
        self._selection = selection
        self.photos = photos
        self.thumbnails = thumbnails
        self.unreadablePhotos = unreadablePhotos
        self.offlinePhotos = offlinePhotos
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(memories) { memory in
                    MemoryViewerPage(
                        tankStartedAt: tankStartedAt,
                        memory: memory,
                        photo: memory.photoID.flatMap { photos[$0] },
                        thumbnail: memory.photoID.flatMap { thumbnails[$0] },
                        photoUnreadable: memory.photoID.map { unreadablePhotos.contains($0) } ?? false,
                        photoNeedsConnection: memory.photoID.map { offlinePhotos.contains($0) } ?? false
                    )
                    .tag(Optional(memory.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: memories.count > 1 ? .always : .never))
            .background(Color.black.ignoresSafeArea())
            .accessibilityIdentifier(AccessibilityID.Memories.viewer)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close, action: onClose)
                        .accessibilityIdentifier(AccessibilityID.Memories.viewerClose)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .environment(\.colorScheme, .dark)
    }
}

/// One memory's page. Public and store-less, so the snapshot suites render it directly.
public struct MemoryViewerPage: View {

    let tankStartedAt: Date
    let memory: TankMemory
    /// The full-size photo, once read.
    let photo: Data?
    /// The card's thumbnail, standing in until the photo is read.
    let thumbnail: Data?
    /// Whether the full-size photo could not be read: the page stops waiting for it.
    let photoUnreadable: Bool
    /// Whether the full-size photo is only in iCloud, which could not be reached: the page
    /// keeps the thumbnail and says the full photo comes back online.
    let photoNeedsConnection: Bool

    public init(
        tankStartedAt: Date,
        memory: TankMemory,
        photo: Data?,
        thumbnail: Data?,
        photoUnreadable: Bool = false,
        photoNeedsConnection: Bool = false
    ) {
        self.tankStartedAt = tankStartedAt
        self.memory = memory
        self.photo = photo
        self.thumbnail = thumbnail
        self.photoUnreadable = photoUnreadable
        self.photoNeedsConnection = photoNeedsConnection
    }

    public var body: some View {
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
            if let image = MemoryImage.image(photo ?? thumbnail) {
                image
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(Text("Memories.Photo", bundle: .module))
            } else if photoUnreadable || photoNeedsConnection {
                Image(systemName: "photo")
                    .font(.system(size: 44, weight: .regular))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            } else {
                ProgressView()
                    .tint(.white)
            }
        } else if let caption = memory.caption {
            // A line kept without a photo (from before a photo was required) is the memory
            // itself: large, where the photo would be.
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
            MemoryDayText(memory: memory, tankStartedAt: tankStartedAt)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(memory.createdAt, format: .dateTime.day().month(.wide).year())
                .font(.subheadline)
                .foregroundStyle(.secondary)
            // Plain and quiet, never an error: the photo is safe, only the full size waits.
            if memory.photoID != nil, photo == nil, photoNeedsConnection {
                Text("Memories.Viewer.NeedsConnection", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
