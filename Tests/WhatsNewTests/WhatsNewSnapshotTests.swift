#if os(iOS)
import AppTesting
import Foundation
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import WhatsNew

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct WhatsNewSnapshotTests {

    /// The screen is a `ScrollView`, so the *content* is what gets rendered -
    /// `.sizeThatFits` on the outer view would either clip to a viewport or
    /// fail outright, since a scroll view declines to declare a height.
    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = WhatsNewScreenContent(releases: variant.releases, seenUpTo: variant.seenUpTo)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        /// The catalog as it actually ships, with everything already read - the
        /// steady state, and the one that has to stay legible as releases
        /// accumulate.
        case shipped
        /// The same catalog for a reader who skipped two updates, so the badge
        /// renders and the boundary between marked and unmarked is visible.
        case shippedWithUnseen
        /// The newest release alone, badged: what the top of the screen looks
        /// like, and the only place all three entry kinds sit together.
        case latestRelease

        var releases: [ChangelogRelease] {
            switch self {
            case .shipped, .shippedWithUnseen: return Changelog.releases
            case .latestRelease:               return Array(Changelog.releases.prefix(1))
            }
        }

        /// Taken from the catalog rather than hardcoded, so adding a release
        /// re-aims the boundary instead of quietly making a variant that once
        /// showed badges show none.
        var seenUpTo: String {
            switch self {
            case .shipped:
                return Changelog.latestVersion
            case .shippedWithUnseen:
                return Changelog.releases.dropFirst(2).first?.version ?? ""
            case .latestRelease:
                return Changelog.releases.dropFirst().first?.version ?? ""
            }
        }

        var label: String { rawValue }
    }
}
#endif
