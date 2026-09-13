import ComposableArchitecture
import Models
import SwiftUI

/// The watch tank glance rendered from a snapshot alone, for the phone surfaces
/// that show a watch: the App Store screenshot deck's watch frames and onboarding's
/// home-screen page.
///
/// `TankGlancePage` is store-bound, so a caller outside this module can't mount
/// it. This wraps it in a store seeded with the given snapshot and nothing else,
/// which is safe because the glance is read-only: it sends no actions, so no
/// effect runs and no dependency resolves — in particular `WatchAppFeature.onLoad`
/// (which activates `WCSession`, the phone-side launch stall) is never reached.
/// `WatchAppView` is what drives that, and it isn't used here.
///
/// The page is authored for a watch canvas and has no scroll container, so pin
/// it to `TankGlanceShowcase.canvas` rather than handing it a phone-sized frame
/// — the same thing `WatchPagesSnapshotTests` does to render the page on the iOS
/// host. A caller that needs it bigger scales the pinned canvas; it must not
/// widen the frame, which would keep the fonts and stretch everything around
/// them.
public struct TankGlanceShowcase: View {

    /// The 45 mm watch canvas the page is laid out for, in points.
    public static let canvas = CGSize(width: 198, height: 242)

    @State private var store: StoreOf<WatchAppFeature>

    public init(snapshot: WatchTankSnapshot) {
        _store = State(
            initialValue: Store(initialState: WatchAppFeature.State(snapshot: snapshot)) {
                WatchAppFeature()
            }
        )
    }

    public var body: some View {
        TankGlancePage(store: store)
    }
}
