import Models
import SharedUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// One tank's memories as a row of cards, in the order they are handed in (the caller sorts them
/// by when they were kept): each card the photo's thumbnail (or, for a line kept without one, an
/// opening quote), which day of the tank it was ("Day 12"), the date, and its line. A tap on a card calls `onMemoryTapped`, which opens it full screen
/// (`MemoryViewerView`).
///
/// **The day, not the stage.** A growth stage is the app's bookkeeping; what a reader keeps a
/// memory of is a day of their own with their creature, so the card says which day. A tank keeps
/// one memory a day, so the day also names the card. **Not the creature's name:** every surface
/// that draws the row already names it (the sheet's and the entry's hero, the Memories segment's
/// header), so "Day 12 with Goldie" under each card only repeated it.
///
/// Only the memories there are: a day that has none leaves no gap, since a missed day is not
/// something to be reminded of.
///
/// The row scrolls sideways past its container's margins, so a card never ends cut against the
/// padding. Each card is one VoiceOver element ("Photo, Day 12, 24 Nov, Walked to the park
/// after work").
///
/// Ink is hierarchical (`.primary`, `.secondary`), so the row follows whatever foreground the
/// surface sets: the semantic colours on a sheet, `sceneOverlayForegroundStyle` over the water.
public struct MemoryCardRow: View {

    let tankStartedAt: Date
    let memories: [TankMemory]
    let thumbnails: [UUID: Data]
    let onMemoryTapped: (TankMemory.ID) -> Void

    /// Grows with the text under it, so a card's line keeps its measure at large sizes.
    @ScaledMetric(relativeTo: .subheadline) private var cardWidth: CGFloat = 148

    /// - Parameters:
    ///   - tankStartedAt: when its tank began, which a memory's day is counted from.
    public init(
        tankStartedAt: Date,
        memories: [TankMemory],
        thumbnails: [UUID: Data],
        onMemoryTapped: @escaping (TankMemory.ID) -> Void = { _ in }
    ) {
        self.tankStartedAt = tankStartedAt
        self.memories = memories
        self.thumbnails = thumbnails
        self.onMemoryTapped = onMemoryTapped
    }

    public var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(memories) { memory in
                    Button {
                        onMemoryTapped(memory.id)
                    } label: {
                        card(memory)
                            // The whole card takes the tap, the gaps in its text included.
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityID.Memories.card)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func card(_ memory: TankMemory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            picture(memory)
                .frame(width: cardWidth, height: cardWidth)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                MemoryDayText(memory: memory, tankStartedAt: tankStartedAt)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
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
    private func picture(_ memory: TankMemory) -> some View {
        if let photoID = memory.photoID {
            if let image = MemoryImage.image(thumbnails[photoID]) {
                image
                    .resizable()
                    .scaledToFill()
                    .accessibilityLabel(Text("Memories.Photo", bundle: .module))
            } else {
                // Loading, or the file could not be read: the card keeps its shape.
                placeholder(systemName: "photo")
                    .accessibilityLabel(Text("Memories.Photo", bundle: .module))
            }
        } else {
            // A line kept without a photo, which only memories from before 2026-11-24 can be:
            // a memory needs a photo now. Never deleted, so still drawn: the card's square
            // carries a quote mark, and the line reads under it as on every card.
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
}

/// A tank's memories under a *Memories* header: the creature detail sheet's section under its
/// stats, and an archived creature's Gallery entry. With no memories it says, in one line, how
/// one is made (the camera button on the tank); callers that should not say so (a completed
/// tank, which no longer has the button) leave the section out instead.
public struct MemoriesSection: View {

    let tankStartedAt: Date
    let memories: [TankMemory]
    let thumbnails: [UUID: Data]
    let onMemoryTapped: (TankMemory.ID) -> Void

    public init(
        tankStartedAt: Date,
        memories: [TankMemory],
        thumbnails: [UUID: Data],
        onMemoryTapped: @escaping (TankMemory.ID) -> Void = { _ in }
    ) {
        self.tankStartedAt = tankStartedAt
        self.memories = memories
        self.thumbnails = thumbnails
        self.onMemoryTapped = onMemoryTapped
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Memories.Title", bundle: .module)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            if memories.isEmpty {
                MemoriesEmptyLine()
                    .foregroundStyle(.secondary)
            } else {
                MemoryCardRow(
                    tankStartedAt: tankStartedAt,
                    memories: memories,
                    thumbnails: thumbnails,
                    onMemoryTapped: onMemoryTapped
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The one line that says how a memory is made, for wherever there are none yet: "Keep a
/// memory of each day with the camera on the tank." Never a failure, never red: it points at
/// the button, it does not count anything missed. The caller sets its ink.
public struct MemoriesEmptyLine: View {

    public init() {}

    public var body: some View {
        Text("Memories.Empty", bundle: .module)
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// "Day 12": which day of the tank a memory was kept on, Day 1 being the day it started, counted
/// in calendar days as the tank's own day count is (`TankDayCounter`).
struct MemoryDayText: View {

    let memory: TankMemory
    let tankStartedAt: Date

    @Environment(\.calendar) private var calendar

    var body: some View {
        let day = TankDayCounter.dayNumber(startedAt: tankStartedAt, now: memory.createdAt, calendar: calendar)
        Text("Memories.Day \(day)", bundle: .module)
    }
}

/// A memory photo's HEIC data as an image, or `nil` while it has not loaded or could not be
/// decoded.
public enum MemoryImage {

    public static func image(_ data: Data?) -> Image? {
        #if canImport(UIKit)
        guard let data, let image = UIImage(data: data) else { return nil }
        return Image(uiImage: image)
        #else
        return nil
        #endif
    }
}
