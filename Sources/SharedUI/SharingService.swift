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
    /// The rolling-7-day steps summary, shared from the weekly stats sheet.
    case statsSummary(StatsShareData)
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

/// One all-time record line on the share card's premium section — a label and
/// a pre-formatted value (e.g. "Best day" / "18,432 steps"). The Stats feature
/// builds and localizes these (it owns the records data + catalog); the card
/// just lays them out, so `SharedUI` needs no records logic of its own.
public struct ShareStatRecord: Equatable, Sendable, Identifiable {
    public let label: String
    public let value: String
    public var id: String { label }

    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

/// Data for the stats share card — the rolling-7-day step series
/// plus the window bounds, and an optional all-time records section. The Stats
/// feature packs this from its `State`; the card formats the date range and
/// totals itself. `records` is empty for free users (weekly-only card) and
/// carries the subscriber's brag lines otherwise.
public struct StatsShareData: Equatable, Sendable {
    public let steps: [DayCount]
    public let windowStart: Date
    /// Exclusive end — start-of-day after the last day in the window.
    public let windowEnd: Date
    /// All-time records (premium); empty renders the weekly-only card.
    public let records: [ShareStatRecord]

    public init(
        steps: [DayCount],
        windowStart: Date,
        windowEnd: Date,
        records: [ShareStatRecord] = []
    ) {
        self.steps = steps
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.records = records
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

public struct SharingServiceImpl: SharingService {

    public init() {}

    @MainActor
    public func share(_ content: ShareContent) async {
        #if os(iOS)
        guard let image = Self.renderImage(for: content) else { return }
        present(Self.activityItems(image: image, caption: Self.caption(for: content)))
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
        present([url])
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
        case .statsSummary:
            return String(localized: "Share.Caption.Stats", bundle: .module)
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
        let card: AnyView
        switch content {
        case let .creaturePortrait(record, stageIndex, scene):
            card = AnyView(CreaturePortraitCard(
                record: record,
                stageIndex: stageIndex,
                scene: scene,
                format: format
            ))
        case let .tankProgress(data):
            card = AnyView(TankProgressCard(data: data, format: format))
        case let .creatureRoster(creatures, total):
            card = AnyView(CreatureRosterCard(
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
            ))
        case let .statsSummary(data):
            // The stats card grows vertically with its records section, so it
            // keeps its own authored height rather than taking a format.
            card = AnyView(StatsSummaryCard(data: data))
        }
        let scheme = colorScheme ?? Self.interfaceColorScheme()
        let renderer = ImageRenderer(content: AnyView(card.environment(\.colorScheme, scheme)))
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
    private func present(_ items: [Any]) {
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
        top.present(activity, animated: true)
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
