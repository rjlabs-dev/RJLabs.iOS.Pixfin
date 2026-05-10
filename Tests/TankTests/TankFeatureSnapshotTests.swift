#if os(iOS)
import AppTesting
import ComposableArchitecture
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Tank

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankFeatureSnapshotTests {

    /// Empty state — no tank yet. The CTA opens the new-tank flow. Simplest
    /// surface to snapshot since there's no ScrollView and no @Shared
    /// dependency for the layout.
    @Test(arguments: Theme.allCases)
    func snapshotEmptyState(theme: Theme) {
        for device in DeviceConfig.allCases {
            let view = EmptyStateView(onCreateTapped: {})
                .frame(width: device.width)
                .background(.background)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .fixed(width: device.width, height: 600),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "empty-\(theme.label)-\(device.label)"
            )
        }
    }

    // TODO: Active-state and completion-state snapshots — both wrap content
    // in a `ScrollView`, which doesn't have an intrinsic content size and
    // therefore needs the content extracted into a separate view to snapshot
    // cleanly via `.sizeThatFits`. Adding those when iPad layout is also
    // tuned post-art.
}
#endif
