//
//  SpeciesDetailCalloutSnapshotTests.swift
//  Pixfin
//
//  Created by Rokas on 28/08/2026.
//

#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Encyclopedia

/// The species detail's collection framing: the status strip, and the note that
/// stands in for the raise-next button while a tank is running.
///
/// They are snapshotted apart from `SpeciesDetailContent` on purpose: that
/// view's inner half is reused verbatim by the gallery entry and the creature
/// detail, and the whole of it is already baselined across five species and
/// every language, so folding collection-flavoured chrome into it would
/// re-record all of that to test two small views. Keeping them store-less also
/// means the blocked state renders without seating a tank into the shared
/// slice.
///
/// **`RaiseNextButton` is deliberately absent.** It is a navigation-bar item,
/// and no suite in the repo renders a navigation bar - so drawing it here would
/// draw it with no bar to supply its glass capsule and no toolbar to lay it
/// out, i.e. as bare tinted text floating in a `VStack`, which is a picture of
/// something the app never shows. A baseline that misleads a reviewer costs
/// more than the localized-label width it would have measured. The one risk
/// worth watching there - a long label crowding the centre-aligned species name
/// out of the bar - is a manual check in the long locales either way, since
/// this composition could never have caught it.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct SpeciesDetailCalloutSnapshotTests {

    @Test(arguments: CalloutVariant.allCases, SnapshotLanguage.allCases)
    func calloutSnapshot(variant: CalloutVariant, language: SnapshotLanguage) {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = VStack(spacing: 24) {
                    SpeciesCollectionStrip(raisedCount: variant.raisedCount, species: species)
                    if !variant.canRaise {
                        RaiseNextBlockedNote()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                .frame(width: device.width)
                .background(.background)
                .snapshotGlassDisabled()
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

    enum CalloutVariant: String, CaseIterable, Sendable {
        /// Arrived from an un-raised gallery cell between tanks: the strip counts
        /// the stages waiting, and the bar carries a live button - so the entry
        /// itself carries nothing but the strip.
        case unraisedBetweenTanks
        /// Already raised, and still offering another - raising a second one is
        /// the point of the collection, not a duplicate. Also strip-only.
        case raisedBetweenTanks
        /// A tank is running, so the bar button is gone and the explanation
        /// takes its place in the entry rather than the button being greyed out.
        case blockedMidTank

        var raisedCount: Int {
            switch self {
            case .unraisedBetweenTanks, .blockedMidTank: 0
            case .raisedBetweenTanks: 3
            }
        }

        var canRaise: Bool {
            switch self {
            case .unraisedBetweenTanks, .raisedBetweenTanks: true
            case .blockedMidTank: false
            }
        }

        var label: String { rawValue }
    }
}
#endif
