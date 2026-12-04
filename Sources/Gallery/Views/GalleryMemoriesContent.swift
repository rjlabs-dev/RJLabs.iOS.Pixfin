import MemoryUI
import Models
import SharedUI
import SwiftUI

/// The Gallery's Memories segment: every tank that kept a memory (`MemoryAlbum`), the running
/// one first, then the archived ones newest first. Each tank is a header (the creature's hero
/// art in its colour morph, its name, when the tank ran) over its memories' cards in the order
/// they were kept, the same cards the creature detail sheet draws (`MemoryCardRow`).
///
/// **Lazy.** A reader may have dozens of tanks, so the groups sit in a `LazyVStack` and each
/// reports when it comes on screen (`onTankAppeared`), which is when its thumbnails are read.
/// That is a per-row visibility signal rather than a one-shot load, which is why it is
/// `.onAppear` and not `.onLoad`; the reducer reads only the photos it has not asked for yet.
///
/// **Read only, and never a reproach.** No control here makes, edits or deletes a memory; a
/// day without one leaves no gap and nothing counts what was missed. With no memories at all
/// it is one line pointing at the camera button on the tank, centred on the page, over a button
/// that takes the reader there (the Tank tab).
///
/// Drawn straight on the Gallery's Open Water backdrop, as the grid's section headers are, so
/// its ink is `sceneOverlayForegroundStyle` and the hero's disc is SharedUI's clear glass.
/// Store-less and `internal`, so the snapshot suite renders it with `.sizeThatFits`.
extension EnvironmentValues {
    /// A fixed moment for the Memories segment to count the running tank's day and average to,
    /// in place of the moment it draws. Nil in the app; the snapshot suite pins it.
    @Entry var galleryMemoriesNow: Date? = nil
}

struct GalleryMemoriesContent: View {

    let album: [MemoryTankGroup]
    let thumbnails: [UUID: Data]
    /// The moment the running tank's day and average are counted to. The live view's is the
    /// moment it draws; the snapshot suite pins one.
    var now: Date = Date()
    var onTankAppeared: (Tank.ID) -> Void = { _ in }
    var onMemoryTapped: (TankMemory.ID) -> Void = { _ in }
    /// A tank is running: the empty state's button reads "Add a memory" and opens its camera,
    /// else "Go to the tank".
    var canAddMemory = true
    var onAddMemoryTapped: () -> Void = {}

    var body: some View {
        if album.isEmpty {
            emptyState
        } else {
            LazyVStack(alignment: .leading, spacing: 32) {
                ForEach(album) { group in
                    VStack(alignment: .leading, spacing: 14) {
                        GalleryMemoryTankHeader(group: group, now: now)
                        MemoryCardRow(
                            tankStartedAt: group.startedAt,
                            memories: group.memories,
                            thumbnails: thumbnails,
                            onMemoryTapped: onMemoryTapped
                        )
                        .sceneOverlayForegroundStyle()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier(AccessibilityID.Gallery.memoriesTank(group.id))
                    .onAppear { onTankAppeared(group.id) }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 24) {
            VStack(spacing: 12) {
                Image(systemName: "camera")
                    .font(.system(size: 40))
                    .sceneOverlayForegroundStyle()
                    .accessibilityHidden(true)
                MemoriesEmptyLine()
                    .multilineTextAlignment(.center)
                    .sceneOverlayForegroundStyle(secondary: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.Gallery.memoriesEmpty)
            Button(action: onAddMemoryTapped) {
                if canAddMemory {
                    Text("Gallery.Memories.AddMemory", bundle: .module)
                } else {
                    Text("Gallery.Memories.GoToTank", bundle: .module)
                }
            }
            // Accent-tinted, like every control that moves the reader forward over the water.
            .glassButtonStyle(tint: .accentColor)
            .frame(maxWidth: 320)
            .accessibilityIdentifier(AccessibilityID.Gallery.memoriesGoToTank)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }
}

/// One tank's header in the Memories segment: the creature's hero art in the colour morph it
/// wore, on a clear glass disc, beside its name (frozen for an archived creature, live for the
/// running one) and two lines, when the tank ran and how it was walked:
///
/// - **Archived:** "3 - 12 Nov 2026 · 10 days" (the locale's range from start to completion and
///   how long it took, the roster's own "N days"), then "62,140 steps · 6,214 steps a day"
///   (every step walked in it, uncapped, as archived, and those steps over those days).
/// - **Running:** "22 Nov 2026 - Now · Day 3" (its day, as the memory cards count them), then
///   "17,400 steps · 5,800 steps a day" (its steps so far, over its days so far).
///
/// The steps line is left out when there are none to tell (an unreadable Health store), rather
/// than saying "0 steps". Shown only: no step number reaches analytics. One VoiceOver element,
/// a header.
struct GalleryMemoryTankHeader: View {

    let group: MemoryTankGroup
    let now: Date

    @Environment(\.calendar) private var calendar

    @ScaledMetric(relativeTo: .headline) private var discSize: CGFloat = 52

    var body: some View {
        HStack(spacing: 12) {
            hero
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: group.name)
                    .font(.headline)
                    .lineLimit(2)
                    .sceneOverlayForegroundStyle()
                Group {
                    Text("Gallery.Memories.Pair \(datesText) \(daysText)", bundle: .module)
                    if let walkedText {
                        walkedText
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                .sceneOverlayForegroundStyle(secondary: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var hero: some View {
        Group {
            if let art = group.species.image(.hero, variant: group.variantID) {
                art.resizable().scaledToFit()
            } else {
                Image(systemName: group.species.symbolPlaceholder)
                    .font(.system(size: 22, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .sceneOverlayForegroundStyle()
            }
        }
        .padding(6)
        .frame(width: discSize, height: discSize)
        .glassSurface(in: Circle(), clear: true)
        .accessibilityHidden(true)
    }

    /// The date range, or the start and "Now" while the tank runs. `Text(_:format:)` resolves
    /// through the environment locale, as the roster's dates do, where `formatted()` would read
    /// the process locale.
    private var datesText: Text {
        if let completedAt = group.completedAt {
            return Text(
                min(group.startedAt, completedAt)..<max(group.startedAt, completedAt),
                format: Date.IntervalFormatStyle(date: .abbreviated, time: .omitted)
            )
        }
        let started = Text(group.startedAt, format: Date.FormatStyle.dateTime.day().month(.abbreviated).year())
        return Text("Gallery.Memories.Dates.Running \(started)", bundle: .module)
    }

    /// "10 days" once archived, "Day 3" while the tank runs.
    private var daysText: Text {
        group.isRunning
            ? Text("Gallery.Memories.Day \(group.day(now: now, calendar: calendar))", bundle: .module)
            : Text("Gallery.Roster.Row.Days \(group.days)", bundle: .module)
    }

    /// "62,140 steps · 6,214 steps a day", or `nil` with no steps to tell.
    private var walkedText: Text? {
        guard let average = group.averageStepsPerDay(now: now, calendar: calendar) else { return nil }
        let steps = Text("Gallery.Memories.Steps \(Text(group.steps, format: .number))", bundle: .module)
        let perDay = Text("Gallery.Memories.StepsADay \(Text(average, format: .number))", bundle: .module)
        return Text("Gallery.Memories.Pair \(steps) \(perDay)", bundle: .module)
    }
}
