import ComposableArchitecture
import Models
import SwiftUI
import UIKit
#if os(iOS)
// UIKit forward-declares `@class INPerson` for `UIActivityItemSource`'s
// optional `activityViewControllerShareRecipients:` and never imports Intents,
// so which module owns that class depends on what else the compile has loaded.
// Without this import `ShareCardItemSource`'s conformance below serializes the
// reference as `UIKit.INPerson`, and any consumer that can see the real
// declaration then fails to resolve it and warns. Importing Intents here pins
// the reference to the module that actually declares the class.
import Intents
import LinkPresentation
#endif

/// What the user is sharing — a domain descriptor, never a pre-rendered
/// image. Reducers fire `share(.creaturePortrait(record, stageIndex:scene:))` and a `TestStore`
/// asserts exactly that, with no rendering involved; `SharingService` is the
/// only place that turns a descriptor into pixels.
public enum ShareContent: Equatable, Sendable {
    /// The creature as a portrait card, rendered at the given growth-stage
    /// index (clamped to the species's stages). The gallery cell shares its
    /// matured stage; the entry detail shares whichever stage the scrubber
    /// is currently on.
    ///
    /// `scene` is the journey the tank swam, resolved by the caller because the
    /// card cannot reach `JourneyRepository` from here. `nil` falls back to the
    /// flat theme gradient — see `ShareWaterBackdrop`.
    case creaturePortrait(GalleryRecord, stageIndex: Int, scene: JourneyScene?)
    /// The *in-progress* tank as a day-N progress report, shared from the
    /// active Home screen. The completion card is a trophy — postable once per
    /// finished tank — so it can't carry the share loop on its own; this one is
    /// postable on any day of any tank, which is what makes sharing a habit
    /// rather than an event.
    case tankProgress(TankProgressShareData)
    /// The lifetime creature roster, shared from the Gallery tab. Carries the
    /// creatures to draw plus the true lifetime `total` — those differ when the
    /// roster overflows the card's grid, and the headline states the total.
    case creatureRoster(creatures: [RosterShareCreature], total: Int)
    /// The reader's walking plan and how it is going, shared from the Progress tab.
    case progressSummary(ProgressShareData)
    /// One memory a tank kept, shared from the full-screen memory viewer: its photo, its line
    /// and which day of the tank it was, with the creature on the tank's water.
    case memory(MemoryShareData)
}

/// One entry on the roster share card. A flattened projection of a
/// `GalleryRecord` — just the name and species the card draws — so the payload
/// a reducer test asserts stays small and readable.
public struct RosterShareCreature: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let name: String
    public let species: Species
    /// The creature's colour morph, or `nil` for canonical art. The roster card
    /// draws each creature in the colours it was raised in, so a morph is posted
    /// as that morph rather than as the species' own colouring.
    public let variantID: String?

    public init(id: UUID, name: String, species: Species, variantID: String? = nil) {
        self.id = id
        self.name = name
        self.species = species
        self.variantID = variantID
    }
}

/// Output shape for a rendered share card.
///
/// Two sizes rather than one because the destinations disagree: an Instagram
/// feed carousel wants 4:5 (a 9:16 card crops badly there), while TikTok photo
/// mode and Stories want 9:16 (a 4:5 card letterboxes with grey bars). The live
/// in-app share sheet only ever uses `.feed`, so nothing but the tests renders
/// `.story`.
public enum ShareCardFormat: String, CaseIterable, Sendable {
    /// 360×450 pt → 1080×1350 px. Instagram feed / carousel, and the default
    /// for the in-app share sheet.
    case feed
    /// 360×640 pt → 1080×1920 px. TikTok photo mode, Stories, Reels covers.
    case story

    /// Authored size in points. `SharingService` renders at scale 3.
    public var size: CGSize {
        switch self {
        case .feed:  return CGSize(width: 360, height: 450)
        case .story: return CGSize(width: 360, height: 640)
        }
    }
}

/// Everything the in-progress progress card draws, packed by `TankFeature`
/// from the same values it already renders the Home tab's bar with — so the
/// card and the home screen can't disagree. The budget and segment count
/// arrive pre-resolved (the caller reads them from the progression rules and
/// the tank's snapshotted segment count); the card only divides and formats,
/// and never re-derives progression math of its own.
public struct TankProgressShareData: Equatable, Sendable {

    public let creatureName: String
    public let species: Species
    public let theme: SpeciesTheme
    /// The tank's journey at its current steps progress — the water the card is
    /// drawn on, so a shared card looks like the tank the user has been
    /// watching rather than a flat biome swatch. Resolved by the caller (the
    /// card can't reach the journey catalog); `nil` falls back to the theme
    /// gradient the cards drew before.
    public let scene: JourneyScene?
    /// Index into `species.growthStages` for the sprite + stage caption
    /// (clamped by the card).
    public let stageIndex: Int
    /// 1-based tank day — the card's headline number.
    public let dayNumber: Int

    public let stepDelta: Int
    public let stepBudget: Int
    /// The segments the bar is drawn with - the tank's growth segments, one per
    /// stage transition, exactly as the Home tab's bar draws them.
    public let segmentsPerBar: Int

    /// Today's contribution — the "you did this today" line above the
    /// tank-cumulative total. `nil` when Health steps aren't readable (denied
    /// access reads as no data), and the card then leaves the line out rather
    /// than printing a misleading zero.
    public let todaySteps: Int?

    /// The tank's colour morph, or `nil` for canonical art. Threaded through
    /// the payload rather than resolved by the card, because the card draws and
    /// never derives.
    public let variantID: String?

    public init(
        creatureName: String,
        species: Species,
        theme: SpeciesTheme,
        stageIndex: Int,
        dayNumber: Int,
        stepDelta: Int,
        stepBudget: Int,
        segmentsPerBar: Int,
        todaySteps: Int?,
        scene: JourneyScene? = nil,
        variantID: String? = nil
    ) {
        self.creatureName = creatureName
        self.species = species
        self.theme = theme
        self.scene = scene
        self.stageIndex = stageIndex
        self.dayNumber = dayNumber
        self.stepDelta = stepDelta
        self.stepBudget = stepBudget
        self.segmentsPerBar = segmentsPerBar
        self.todaySteps = todaySteps
        self.variantID = variantID
    }
}

/// Everything the Progress tab's share card draws, packed by the tab from what its own cards draw:
/// Your plan's goal and bar, Changes' since-start row, Goals met's count and week, and Your
/// companion's creature at today's stage. So the card cannot drift from the screen: every number
/// on it is one the tab has already worked out, and the card lays them out without working any of
/// them out again.
///
/// **The reader's own post, so it never states a drop or a zero.** The rise is carried only when
/// the reader walks more than in the week before their plan, and Goals met only once one is met; a
/// card with neither is the plan on its own, which is still worth posting.
///
/// Health numbers go no further than this: the card is an image the reader chooses to post, as the
/// other cards are, and nothing here rides an analytics event.
public struct ProgressShareData: Equatable, Sendable {

    /// Today's goal, the number Your plan leads with - "5,300 steps a day", under "My plan".
    public let goal: Int
    /// How many more steps a day the reader walks than in the week before their plan started -
    /// Changes' since-start row, the last seven days against the week the plan was set from. Only
    /// ever above zero: `nil` for no row, and for a row that did not go up.
    public let rise: Int?
    /// Your plan's bar, or `nil` until the plan's first day is known, when the tab's bar waits too.
    public let bar: Bar?
    /// Goals met, or `nil` before the first one: a zero is not a thing to post.
    public let goalsMet: GoalsMet?
    /// The running tank's creature, or `nil` with no tank - the Home tab on the theme step.
    public let companion: Companion?

    public init(
        goal: Int,
        rise: Int? = nil,
        bar: Bar? = nil,
        goalsMet: GoalsMet? = nil,
        companion: Companion? = nil
    ) {
        self.goal = goal
        self.rise = rise
        self.bar = bar
        self.goalsMet = goalsMet
        self.companion = companion
    }

    /// Your plan's bar, in whichever of its two shapes the tab draws it: the way from the plan's
    /// first goal to the target, or, for a plan that started at the target or past it, today's goal
    /// against the target on a scale. The tab decides which; the card only draws it.
    public enum Bar: Equatable, Sendable {
        /// From the goal the plan started at to the daily goal it rises toward, filled to today's
        /// goal: "Start: 4,800" under its left end and "Target: 8,000" under its right. `fraction`
        /// is how much of it is filled, `0...1`: the tab's own share of the way, never below the
        /// start.
        case fromStart(start: Int, target: Int, fraction: Double)
        /// Today's goal against the daily goal the plan rises toward, on a scale from nothing:
        /// "Your plan: 11,100" over the plan's pointer and "Target: 8,000" under the target's
        /// (`WalkPlanTargetScale`). For a plan that started at the target or past it, which never
        /// had a way to go: a bar from its start would read as a fall to the target.
        case againstTarget(goal: Int, target: Int)
    }

    /// Goals met: how many days since the plan started met their goal, and this week a day at a
    /// time under the tank's ring.
    public struct GoalsMet: Equatable, Sendable {
        /// At least one.
        public let count: Int
        /// This week, seven days in the reader's calendar, its first weekday first.
        public let week: [Day]

        public init(count: Int, week: [Day]) {
            self.count = count
            self.week = week
        }

        /// One day of the week, as its ring draws it.
        public struct Day: Equatable, Sendable, Identifiable {
            public let day: DayKey
            /// How much of the day's goal was walked, `0...1`: nothing for a day still to come, or
            /// one before the plan started.
            public let fraction: Double
            /// The day met its goal: the check.
            public let isMet: Bool
            public let isToday: Bool

            public var id: DayKey { day }

            public init(day: DayKey, fraction: Double, isMet: Bool, isToday: Bool) {
                self.day = day
                self.fraction = fraction
                self.isMet = isMet
                self.isToday = isToday
            }
        }
    }

    /// The creature, as the card draws it: at today's stage, in the colours it wears.
    public struct Companion: Equatable, Sendable {
        /// The name the reader gave it, drawn as they typed it.
        public let name: String
        public let species: Species
        /// Today's stage, an index into `species.growthStages` (clamped by the card).
        public let stageIndex: Int
        /// The colour morph the creature wears, or `nil` for the species' own colouring.
        public let variantID: String?

        public init(name: String, species: Species, stageIndex: Int, variantID: String? = nil) {
            self.name = name
            self.species = species
            self.stageIndex = stageIndex
            self.variantID = variantID
        }
    }
}

/// Everything the memory share card draws, packed by the screen whose viewer is showing the
/// memory (the creature detail sheet, the Gallery's Memories segment, an archived creature's
/// entry) from what that viewer already holds, so the card shows the picture the reader is
/// looking at.
///
/// **What a reader is proud of is the walk**, so the card leads with the steps walked that day,
/// over the photo. No creature and no name (the photo and the walk are the reader's own; a fish
/// in the corner made it read as an app screenshot), and no "Day 12", which only means something
/// inside the app.
///
/// **The photo rides along as data** (HEIC), the full size when the viewer has read it, else
/// the thumbnail: nothing is read again to share. The photo, the line and the steps go no
/// further than the image the reader chooses to post: nothing of them rides an analytics event.
public struct MemoryShareData: Equatable, Sendable {

    /// The photo as HEIC data.
    public let photo: Data
    /// The memory's line, drawn as the reader typed it.
    public let caption: String?
    /// When the memory was kept, drawn as a date with its year.
    public let date: Date
    /// The steps walked on the memory's calendar day, read from Health as the share starts (the
    /// whole day for a past one, so far for today). `nil` when Health has none to give (no
    /// access, or no steps): the card then leaves the line out rather than print a zero.
    public var steps: Int?
    /// The tank's theme, for the water's fallback gradient and its ink.
    public let theme: SpeciesTheme
    /// The tank's journey where the creature was that day, resolved by the caller, which can
    /// reach the journey catalog; `nil` falls back to the theme gradient.
    public let scene: JourneyScene?

    public init(
        photo: Data,
        caption: String?,
        date: Date,
        steps: Int? = nil,
        theme: SpeciesTheme,
        scene: JourneyScene? = nil
    ) {
        self.photo = photo
        self.caption = caption
        self.date = date
        self.steps = steps
        self.theme = theme
        self.scene = scene
    }

    /// The card for `memory` from what a viewer holds: its full-size photo if read (`photos`),
    /// else its thumbnail. `nil` while neither has been read, so the share would post a card
    /// with a hole in it; the viewer's Share stays off then (`canShare`). The steps are left for
    /// the share to read.
    public static func make(
        memory: TankMemory,
        theme: SpeciesTheme,
        scene: JourneyScene?,
        photos: [UUID: Data],
        thumbnails: [UUID: Data]
    ) -> MemoryShareData? {
        guard let photo = photos[memory.photoID] ?? thumbnails[memory.photoID] else { return nil }
        return MemoryShareData(photo: photo, caption: memory.caption, date: memory.createdAt, theme: theme, scene: scene)
    }

    /// Whether a viewer holding `photos` and `thumbnails` has enough of `memory` to share it:
    /// its photo read, full size or thumbnail.
    public static func canShare(_ memory: TankMemory, photos: [UUID: Data], thumbnails: [UUID: Data]) -> Bool {
        photos[memory.photoID] != nil || thumbnails[memory.photoID] != nil
    }

    /// Where along its journey's water the creature was at `stageIndex`, `0...1`: the share
    /// card draws the water of that day rather than the tank's end, the way the bar's
    /// progress moves the scene. One stage line per growth stage, so the stage's share of the
    /// stages after the first.
    public static func journeyProgress(species: Species, stageIndex: Int) -> Double {
        let lastStage = species.growthStages.count - 1
        guard lastStage > 0 else { return 0 }
        return min(1, max(0, Double(stageIndex) / Double(lastStage)))
    }
}

/// Renders a `ShareContent` to an image and presents the system share sheet.
///
/// Lives in `SharedUI`, not `AppDependencies`: it renders SwiftUI cards via
/// `ImageRenderer`, and `AppDependencies` imports only `Models` — it can't
/// reach the card views or the sprite resolver. Every feature already
/// depends on `SharedUI`, so `@Dependency(\.sharingService)` is reachable
/// everywhere, and `AppTesting` depends on it too, so the test stubs land
/// alongside the other dependency stubs.
///
/// Kept as a `@Dependency` so reducers fire sharing through an effect (never
/// inline) and tests can suppress it (Inert), assert it must not be called
/// (Unimplemented), or capture exactly what was shared (Recording).
public protocol SharingService: Sendable {
    func share(_ content: ShareContent) async
    /// Shares a plain link.
    ///
    /// A second operation rather than another `ShareContent` case, because
    /// every case there renders to a card and this one has no pixels at all -
    /// folding it in would give `renderImage` and `caption` a branch each with
    /// nothing to return. What the receiving app unfurls is the page's own
    /// Open Graph metadata, which is why no caption rides along: unlike the
    /// cards, here the link *is* the payload.
    func shareURL(_ url: URL) async
}

/// The card a `ShareContent` posts as, drawn at its authored size (`format.size`): what
/// `SharingService` renders to pixels, and what a screen offering a choice of cards shows the
/// reader before the share, so the preview and the post cannot differ.
public struct ShareCardView: View {

    let content: ShareContent
    let format: ShareCardFormat

    public init(content: ShareContent, format: ShareCardFormat = .feed) {
        self.content = content
        self.format = format
    }

    public var body: some View {
        switch content {
        case let .creaturePortrait(record, stageIndex, scene):
            CreaturePortraitCard(
                record: record,
                stageIndex: stageIndex,
                scene: scene,
                format: format
            )
        case let .tankProgress(data):
            TankProgressCard(data: data, format: format)
        case let .creatureRoster(creatures, total):
            CreatureRosterCard(
                creatures: creatures.map {
                    CreatureRosterCard.RosterCreature(
                        id: $0.id,
                        name: $0.name,
                        species: $0.species,
                        variantID: $0.variantID
                    )
                },
                total: total,
                format: format
            )
        #if os(iOS)
        case let .progressSummary(data):
            ProgressSummaryCard(data: data, format: format)
        case let .memory(data):
            MemoryShareCard(data: data, format: format)
        #else
        // iOS-only cards; the watch never shares anything (`renderImage` returns nil for them).
        case .progressSummary, .memory:
            EmptyView()
        #endif
        }
    }
}

public struct SharingServiceImpl: SharingService {

    public init() {}

    @MainActor
    public func share(_ content: ShareContent) async {
        #if os(iOS)
        guard let image = Self.renderImage(for: content) else { return }
        await present(Self.activityItems(image: image, caption: Self.caption(for: content)))
        #endif
        // watchOS has no share-sheet surface — no-op. Sharing is iOS-only; the
        // watch never renders or presents share cards.
    }

    @MainActor
    public func shareURL(_ url: URL) async {
        #if os(iOS)
        // The URL alone, with no companion caption. A `String` beside it would
        // become the item several targets prefer, and the point of this share is
        // the link the receiver unfurls.
        await present([url])
        #endif
    }

    #if os(iOS)
    /// The activity items handed to `UIActivityViewController`: the card as a
    /// metadata-carrying source, then the caption.
    ///
    /// **The image goes first, and it is wrapped rather than passed raw.** The
    /// share sheet builds its header preview from the first item that can
    /// describe itself, and a bare `String` can't — so a caption-first payload
    /// rendered as a generic text-document icon ("A" with a cursor) instead of
    /// the card the user is about to post. Only a `UIActivityItemSource` can
    /// supply `LPLinkMetadata`, which is what puts a real thumbnail and title
    /// up there.
    ///
    /// Both items still go to the target, so the caption keeps pre-filling the
    /// composer — ordering only decides what the header shows. Deliberately no
    /// App Store URL: several targets prefer a link over an attachment and
    /// would swap the card for a URL unfurl, and the card is the whole point.
    ///
    /// `internal` so a test can assert the shape without presenting a sheet.
    static func activityItems(image: UIImage, caption: String) -> [Any] {
        [ShareCardItemSource(image: image, title: caption), caption]
    }
    #endif

    /// The pre-filled composer text for `content`. `internal` so tests can
    /// assert the caption without presenting a share sheet.
    ///
    /// Localized (English-only today) rather than hardcoded, so adding a locale
    /// is a catalog entry. The creature name is user data and is interpolated
    /// verbatim.
    static func caption(for content: ShareContent) -> String {
        switch content {
        case let .creaturePortrait(record, _, _):
            return String(
                localized: "Share.Caption.Completion \(record.creatureName)",
                bundle: .module
            )
        case let .tankProgress(data):
            return String(
                localized: "Share.Caption.Progress \(data.dayNumber) \(data.creatureName)",
                bundle: .module
            )
        case let .creatureRoster(_, total):
            return String(localized: "Share.Caption.Roster \(total)", bundle: .module)
        case let .progressSummary(data):
            // The plan, named by its goal. Formatted here rather than left to the format string,
            // whose integer specifier carries no digit grouping: "5,300", not "5300".
            return String(localized: "Share.Caption.Plan \(data.goal.formatted())", bundle: .module)
        // The walk, as the card leads with it; without steps, the tag alone. Never the line,
        // which is the reader's to write under their post. Grouped here, as the plan's goal is:
        // the format string's own specifier carries no digit grouping.
        case let .memory(data):
            guard let steps = data.steps else { return "#Pixfin" }
            return String(localized: "Share.Caption.Memory \(steps.formatted())", bundle: .module)
        }
    }

    /// Renders the card for `content` at share resolution. `internal` +
    /// `@MainActor` so a snapshot/unit test can exercise the render path
    /// directly without spinning up the share sheet.
    ///
    /// `format` picks the aspect: the in-app share sheet always uses `.feed`
    /// (the carousel shape).
    ///
    /// `colorScheme` decides the appearance the card is drawn in, and passing it
    /// is not optional in spirit: **`ImageRenderer` inherits no trait from the
    /// screen**, so a card rendered without one takes SwiftUI's default (Light)
    /// regardless of what the user is looking at. Since the cards now follow the
    /// appearance rather than pinning dark — that pin is what made a Light-mode
    /// tank share as a dark card — getting this wrong is directly visible.
    /// `nil` resolves it from the key window, which is what the app wants; the
    /// snapshot suites pin it instead.
    @MainActor
    static func renderImage(
        for content: ShareContent,
        format: ShareCardFormat = .feed,
        colorScheme: ColorScheme? = nil
    ) -> UIImage? {
        #if !os(iOS)
        // Drawn with the tank's ring and the plan's words, or a photo decoded through UIKit,
        // which are iOS-only - and the watch never shares anything, so there is nothing to
        // draw them for.
        switch content {
        case .progressSummary, .memory: return nil
        default: break
        }
        #endif
        let card = ShareCardView(content: content, format: format)
        let scheme = colorScheme ?? Self.interfaceColorScheme()
        let renderer = ImageRenderer(content: card.environment(\.colorScheme, scheme))
        // Cards are authored in points; scale 3 → 1080×1350 (feed) or
        // 1080×1920 (story) px.
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// The appearance the app is currently showing, read off the key window.
    ///
    /// The window is the right source rather than `UITraitCollection.current`:
    /// this runs from a detached effect, not inside a view update, where
    /// `.current` is unspecified. It also picks up the in-app Appearance
    /// override, since that is applied as a `preferredColorScheme` at the window
    /// root — so a user forcing Light inside a Dark system gets a Light card.
    @MainActor
    static func interfaceColorScheme() -> ColorScheme {
        #if os(iOS)
        let style = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .windows
            .first { $0.isKeyWindow }?
            .traitCollection
            .userInterfaceStyle
        return style == .dark ? .dark : .light
        #else
        return .dark
        #endif
    }

    #if os(iOS)
    @MainActor
    private func present(_ items: [Any]) async {
        guard
            let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
            let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first,
            var top = window.rootViewController
        else { return }

        while let presented = top.presentedViewController { top = presented }

        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // On a regular size class iOS presents the sheet as a popover, which
        // crashes without a source anchor — pin it to the presenter's centre.
        if let popover = activity.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            activity.completionWithItemsHandler = { _, _, _, _ in
                continuation.resume()
            }
            top.present(activity, animated: true)
        }
    }
    #endif
}

#if os(iOS)
/// Wraps the rendered share card so the system share sheet can show it in the
/// header, instead of the generic text-document icon it falls back to when no
/// item describes itself.
///
/// `UIActivityItemSource` is the only way to hand `UIActivityViewController` an
/// `LPLinkMetadata`, and `LPLinkMetadata` is what the header reads for its
/// thumbnail and title. Everything else here is the plain contract: the item
/// IS the image, for every activity type.
final class ShareCardItemSource: NSObject, UIActivityItemSource {

    private let image: UIImage
    private let title: String

    init(image: UIImage, title: String) {
        self.image = image
        self.title = title
        super.init()
    }

    /// Returned before the sheet has resolved the real item. It must be the
    /// same TYPE as the eventual item — the sheet picks which activities to
    /// offer from this placeholder, so returning a `String` here would offer
    /// text-only targets for what is actually an image.
    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any {
        image
    }

    func activityViewController(
        _ controller: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        image
    }

    func activityViewControllerLinkMetadata(
        _ controller: UIActivityViewController
    ) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        // Both: `imageProvider` drives the large preview, `iconProvider` the
        // small leading icon, and which one a given iOS version reads for the
        // header has moved around. Supplying both makes the card show either way.
        metadata.imageProvider = NSItemProvider(object: image)
        metadata.iconProvider = NSItemProvider(object: image)
        return metadata
    }
}
#endif

extension DependencyValues {

    public var sharingService: any SharingService & Sendable {
        get { self[SharingServiceKey.self] }
        set { self[SharingServiceKey.self] = newValue }
    }

    public enum SharingServiceKey: DependencyKey {
        public static let liveValue: any SharingService & Sendable = SharingServiceImpl()
    }
}
