import ComposableArchitecture
import Models
import SwiftUI

/// The watch water-logging page rendered from a snapshot alone - the App Store
/// screenshot deck's second watch frame.
///
/// The sibling of ``TankGlanceShowcase``, and for the same reason:
/// `WaterLogPage` is store-bound, so a caller outside this module can't mount
/// it. This wraps it in a store seeded with the given snapshot and nothing else.
///
/// Safe because a screenshot never taps: the page sends `.logTapped` only from
/// its button, so with no interaction no effect runs and no dependency resolves
/// - in particular `WatchAppFeature.onLoad` (which activates `WCSession`) is
/// never reached. `WatchAppView` is what drives that, and it isn't used here.
///
/// The page shows its "start a tank on your iPhone" empty state unless the
/// snapshot carries an **active, incomplete** tank (`canLogWater`), so a fixture
/// aimed at this frame must leave at least one bar short of its terminal segment.
/// The deck's fixture does: water full, steps 4/5.
///
/// Like the glance, the page is authored for a watch canvas and has no scroll
/// container, so pin it to a real watch canvas rather than handing it a
/// phone-sized frame - see `WatchShowcaseView.canvas`.
public struct WaterLogShowcase: View {

    @State private var store: StoreOf<WatchAppFeature>

    public init(snapshot: WatchTankSnapshot) {
        _store = State(
            initialValue: Store(initialState: WatchAppFeature.State(snapshot: snapshot)) {
                WatchAppFeature()
            }
        )
    }

    public var body: some View {
        WaterLogPage(store: store)
    }
}
