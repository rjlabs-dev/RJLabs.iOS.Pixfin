//
//  EncyclopediaSpeciesDetailSnapshotTests.swift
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

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct EncyclopediaSpeciesDetailSnapshotTests {

    @Test(arguments: SampleSpecies.allCases, SnapshotLanguage.allCases)
    func detailSnapshot(sample: SampleSpecies, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                // A closure is passed so the Varieties rows render the way the
                // shipping screen does - tappable, with a disclosure chevron.
                // Only the goldfish sample has varieties at all, so this moves
                // one sample's baselines and leaves the other four alone.
                let view = SpeciesDetailContent(
                    species: sample.species,
                    onVarietySelected: { _ in }
                )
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
                    named: "\(sample.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The hero photograph, which the suite above cannot see.
    ///
    /// `.image(layout: .sizeThatFits)` proposes a height of **zero**, and a
    /// `.resizable()` image has no intrinsic size to fall back on, so the
    /// photograph resolves to nothing in all ninety of those baselines - the
    /// species name sits directly under the top padding, and has done since long
    /// before the photographs shipped. That is a property of the strategy rather
    /// than of the screen: the real screen is a `ScrollView`, which proposes an
    /// unbounded height, and an aspect-fit image resolves that from its width.
    ///
    /// So this one renders into a real viewport, inside the `ScrollView` and
    /// `containerRelativeFrame` the screen actually uses, which is the only way
    /// to see the photograph at all - and therefore the only way to see the cap
    /// that keeps it inside its own resolution. It clips to the viewport, which
    /// costs nothing: the hero is the first thing on the screen.
    ///
    /// One species and one appearance, because what is under test is the photo's
    /// geometry and no translation or colour scheme moves it. The two devices
    /// are the two shapes the photo has: the iPad config carries a regular size
    /// class, so it renders the rounded plate capped at 724 pt, and the iPhone
    /// one is compact and still bleeds edge to edge with square corners.
    /// `displayScale` is pinned to the device the axis models because the cap is
    /// counted in device pixels, and the configs deliberately leave it unset.
    @Test
    func heroPhotographSnapshot() {
        for device in DeviceConfig.allCases {
            let host = UIHostingController(
                rootView: ScrollView {
                    SpeciesDetailContent(species: SampleSpecies.freshwaterGoldfish.species)
                        .containerRelativeFrame(.horizontal)
                }
                .background(.background)
                .snapshotLanguage(.en)
                .environment(\.displayScale, device.displayScale)
            )
            host.overrideUserInterfaceStyle = .light

            assertSnapshot(
                of: host,
                as: .image(
                    on: device.config,
                    traits: UITraitCollection(userInterfaceStyle: .light)
                ),
                named: "hero-photo-\(device.label)",
                language: .en
            )
        }
    }

    /// One representative per theme. The first three sample the original themes;
    /// the last two were added for Satoyama and Amazon, and they are not more of
    /// the same.
    ///
    /// **They were added as the samples whose art had not shipped**, to reach the
    /// `symbolPlaceholder` fallbacks no other sample rendered. That reason has
    /// since expired on this screen: all thirty-two species now ship a
    /// `-photo.imageset`, and the photograph is the only asset
    /// `SpeciesDetailContent` draws, so no sample reaches its fallback any more.
    /// They still earn their place on the structural grounds below. The species
    /// whose *stage sprites* are still pending: every
    /// Satoyama creature except the illustrated crab and pond turtle, every
    /// Amazon one but the angelfish (whose art shipped long before the biology
    /// correction moved it into that theme), and the reef's two later additions.
    ///
    /// **The salamander also closes the stage list's long end**, which is the one
    /// part of the screen that grows with its species. Seven rows is the longest
    /// ladder in the app and nothing had captured it: the moray is the only
    /// other seven-stage species and has no detail sample. The stingray's three
    /// rows are *not* new in that sense - the octopus is already a three - but
    /// it renders those three through the placeholder path the octopus does not,
    /// which is the point of having it. Two different glyphs come free with the
    /// pair (`lizard.fill`, `diamond.fill`).
    ///
    /// The koi was the other Satoyama candidate and lost on purpose: its stage
    /// names are transliterated rather than translated (*Tosai* / *Nisai* /
    /// *Sansai*, 当歳 in `ja`, 当岁 in `zh-Hans`), which the language axis would
    /// render interestingly, but that is a copy question the content tests
    /// already reach. The salamander covers the structural risk, which snapshots
    /// are the only tool for. Add the koi as a sixth if the transliteration ever
    /// needs eyes on it.
    enum SampleSpecies: String, CaseIterable, Sendable {
        case freshwaterGoldfish
        case tropicalReefOctopus
        case deepSeaJellyfish
        case satoyamaGiantSalamander
        case amazonRiverStingray

        var species: Species {
            switch self {
            case .freshwaterGoldfish:
                return BundledSpeciesRepository().species(id: "goldfish")!
            case .tropicalReefOctopus:
                return BundledSpeciesRepository().species(id: "octopus")!
            case .deepSeaJellyfish:
                return BundledSpeciesRepository().species(id: "jellyfish")!
            case .satoyamaGiantSalamander:
                return BundledSpeciesRepository().species(id: "giant-salamander")!
            case .amazonRiverStingray:
                return BundledSpeciesRepository().species(id: "river-stingray")!
            }
        }

        var label: String { rawValue }
    }
}
#endif
