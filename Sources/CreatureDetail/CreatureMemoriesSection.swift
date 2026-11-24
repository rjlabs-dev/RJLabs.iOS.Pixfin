import Models
import SharedUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The tank's memories in the creature's detail sheet, under its stats: one card per memory in
/// the order the creature grew, each with its photo (or, for a line kept without one, an
/// opening quote), the stage it was kept at, the day, and its line.
///
/// Only the memories there are: a stage that has none leaves no gap, since a missed stage is
/// not something to be reminded of. On a running tank with none yet, one line says how a
/// memory is made instead. A tap on a card opens it full screen (`MemoryViewerView`).
///
/// The row scrolls sideways past the sheet's margins, so a card never ends cut against the
/// padding. Each card is one VoiceOver element ("Photo, Fry, 24 Nov, Walked to the park after
/// work").
struct CreatureMemoriesSection: View {

    let species: Species
    let memories: [TankMemory]
    let thumbnails: [UUID: Data]
    var onMemoryTapped: (TankMemory.ID) -> Void = { _ in }

    /// Grows with the text under it, so a card's line keeps its measure at large sizes.
    @ScaledMetric(relativeTo: .subheadline) private var cardWidth: CGFloat = 148

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CreatureDetail.Memories.Title", bundle: .module)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            if memories.isEmpty {
                Text("CreatureDetail.Memories.Empty", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(memories) { memory in
                            Button {
                                onMemoryTapped(memory.id)
                            } label: {
                                card(memory)
                                    // The whole card takes the tap, the gaps in its text
                                    // included.
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier(AccessibilityID.CreatureDetail.memoryCard)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card(_ memory: TankMemory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            picture(memory)
                .frame(width: cardWidth, height: cardWidth)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(species.growthStage(at: memory.stageIndex).nameKey), bundle: .sharedUI)
                    .font(.subheadline.weight(.semibold))
                Text(memory.createdAt, format: .dateTime.day().month(.abbreviated))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let caption = memory.caption {
                    Text(verbatim: caption)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .padding(.top, 2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: cardWidth, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    func picture(_ memory: TankMemory) -> some View {
        if let photoID = memory.photoID {
            if let image = Self.image(thumbnails[photoID]) {
                image
                    .resizable()
                    .scaledToFill()
                    .accessibilityLabel(Text("CreatureDetail.Memories.Photo", bundle: .module))
            } else {
                // Loading, or the file could not be read: the card keeps its shape.
                placeholder(systemName: "photo")
                    .accessibilityLabel(Text("CreatureDetail.Memories.Photo", bundle: .module))
            }
        } else {
            // A line kept without a photo: the card's square carries a quote mark, and the
            // line itself reads under it as on every card.
            placeholder(systemName: "quote.opening")
                .accessibilityHidden(true)
        }
    }

    private func placeholder(systemName: String) -> some View {
        Rectangle()
            .fill(.regularMaterial)
            .overlay {
                Image(systemName: systemName)
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(.tertiary)
            }
    }

    static func image(_ data: Data?) -> Image? {
        #if canImport(UIKit)
        guard let data, let image = UIImage(data: data) else { return nil }
        return Image(uiImage: image)
        #else
        return nil
        #endif
    }
}
