import SwiftUI

/// Empty state for the Gallery tab when the user has no archived creatures.
///
/// Phrasing tracks the active metric set per the v1.0 spec — "walking and
/// hydrating" pairs with the steps + water dual-metric launch. v1.1 widens
/// to include sleep, v1.2 includes mindful minutes; both updates touch the
/// localized subtitle key only, no view-shape change.
struct GalleryEmptyStateView: View {

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Gallery.EmptyState.Title", bundle: .module)
            } icon: {
                Image(systemName: "fish")
            }
        } description: {
            Text("Gallery.EmptyState.Subtitle", bundle: .module)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}
