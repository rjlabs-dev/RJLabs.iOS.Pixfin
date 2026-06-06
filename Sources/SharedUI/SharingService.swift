import ComposableArchitecture
import Models
import SwiftUI
import UIKit

/// What the user is sharing — a domain descriptor, never a pre-rendered
/// image. Reducers fire `share(.creaturePortrait(record, stageIndex:))` and a `TestStore`
/// asserts exactly that, with no rendering involved; `SharingService` is the
/// only place that turns a descriptor into pixels.
public enum ShareContent: Equatable, Sendable {
    /// The creature as a portrait card, rendered at the given growth-stage
    /// index (clamped to the species's stages). The gallery cell shares its
    /// matured stage; the entry detail shares whichever stage the scrubber
    /// is currently on.
    case creaturePortrait(GalleryRecord, stageIndex: Int)
    /// The rolling-7-day steps + water summary, shared from the weekly stats
    /// sheet.
    case statsSummary(StatsShareData)
}

/// Data for the weekly-stats share card — the rolling-7-day step and
/// water-log series plus the window bounds. The Stats feature packs this from
/// its `State`; the card formats the date range and totals itself.
public struct StatsShareData: Equatable, Sendable {
    public let steps: [DayCount]
    public let water: [DayCount]
    public let windowStart: Date
    /// Exclusive end — start-of-day after the last day in the window.
    public let windowEnd: Date

    public init(steps: [DayCount], water: [DayCount], windowStart: Date, windowEnd: Date) {
        self.steps = steps
        self.water = water
        self.windowStart = windowStart
        self.windowEnd = windowEnd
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
}

public struct SharingServiceImpl: SharingService {

    public init() {}

    @MainActor
    public func share(_ content: ShareContent) async {
        #if os(iOS)
        guard let image = Self.renderImage(for: content) else { return }
        present([image])
        #endif
        // watchOS has no share-sheet surface — no-op. Sharing is iOS-only; the
        // watch never renders or presents share cards.
    }

    /// Renders the card for `content` at share resolution. `internal` +
    /// `@MainActor` so a snapshot/unit test can exercise the render path
    /// directly without spinning up the share sheet.
    @MainActor
    static func renderImage(for content: ShareContent) -> UIImage? {
        let card: AnyView
        switch content {
        case let .creaturePortrait(record, stageIndex):
            card = AnyView(CreaturePortraitCard(record: record, stageIndex: stageIndex))
        case let .statsSummary(data):
            card = AnyView(StatsSummaryCard(data: data))
        }
        let renderer = ImageRenderer(content: card)
        // The card is authored at 360×450 pt; scale 3 → 1080×1350 px, the
        // 4:5 portrait the TikTok/Instagram share clip targets.
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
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

extension DependencyValues {

    public var sharingService: any SharingService & Sendable {
        get { self[SharingServiceKey.self] }
        set { self[SharingServiceKey.self] = newValue }
    }

    public enum SharingServiceKey: DependencyKey {
        public static let liveValue: any SharingService & Sendable = SharingServiceImpl()
    }
}
