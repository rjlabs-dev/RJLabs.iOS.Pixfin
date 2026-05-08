#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Gallery

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct GalleryEntrySnapshotTests {

    /// Octavia / octopus — exercises the non-fish symbol path
    /// (`circle.hexagongrid.fill`) and the tropicalReef gradient.
    private static let record = MockGalleryRepository.seed[1]

    @Test(arguments: Theme.allCases)
    func snapshot(theme: Theme) {
        for device in DeviceConfig.allCases {
            let view = GalleryEntryContent(record: Self.record)
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                .frame(width: device.width)
                .background(.background)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "octavia-\(theme.label)-\(device.label)"
            )
        }
    }
}
#endif
