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
struct EncyclopediaFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let store = withDependencies {
                    $0.speciesRepository = BundledSpeciesRepository()
                    $0.subscriptionService = InertSubscriptionService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { EncyclopediaFeature() }
                    )
                }
                let view = EncyclopediaScreenContent(store: store)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)
                    // The species + locked cells now use clear Liquid Glass, which
                    // can't render offscreen — swap it for the opaque fallback so the
                    // baseline captures layout/content, not the glass appearance.
                    .snapshotGlassDisabled()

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
        case freeUser
        case premiumUser

        var state: EncyclopediaFeature.State {
            var state = EncyclopediaFeature.State()
            state.sectionsByTheme = Dictionary(
                grouping: BundledSpeciesRepository().allSpecies(),
                by: \.theme
            )
            switch self {
            case .freeUser:
                state.$entitlement.withLock { $0 = .notSubscribed }
            case .premiumUser:
                state.$entitlement.withLock { $0 = .lifetime }
            }
            return state
        }

        var label: String { rawValue }
    }
}

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct EncyclopediaSpeciesDetailSnapshotTests {

    @Test(arguments: SampleSpecies.allCases, SnapshotLanguage.allCases)
    func detailSnapshot(sample: SampleSpecies, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let view = SpeciesDetailContent(species: sample.species)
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

    /// One representative per theme. The first three sample the original themes;
    /// the last two were added for Satoyama and Amazon, and they are not more of
    /// the same.
    ///
    /// **They are the only samples whose art has not shipped**, which makes them
    /// the only ones that render either placeholder branch. `SpeciesDetailContent`
    /// falls back to `symbolPlaceholder` twice - once for the hero and once for
    /// the real-world photograph - and goldfish, octopus and jellyfish all ship
    /// both, so until these two existed neither fallback appeared in a single
    /// baseline. Fourteen of thirty species render through them today: every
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

/// The two blocks the species detail wraps around `SpeciesDetailContent`.
///
/// They are snapshotted apart from that content on purpose: it is reused
/// verbatim by the gallery entry and the creature detail and is already
/// baselined across five species and every language, so folding a
/// collection-flavoured strip into it would re-record all of that to test two
/// small views. Keeping them store-less also means the blocked state renders
/// without seating a tank into the shared slice.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct SpeciesDetailCalloutSnapshotTests {

    @Test(arguments: CalloutVariant.allCases, SnapshotLanguage.allCases)
    func calloutSnapshot(variant: CalloutVariant, language: SnapshotLanguage) {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let view = VStack(spacing: 24) {
                    SpeciesCollectionStrip(raisedCount: variant.raisedCount, species: species)
                    RaiseNextCallout(canRaise: variant.canRaise, onTap: {})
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
        /// the stages waiting and the CTA is live.
        case unraisedBetweenTanks
        /// Already raised, and still offering another - raising a second one is
        /// the point of the collection, not a duplicate.
        case raisedBetweenTanks
        /// A tank is running, so the CTA is replaced by the explanation rather
        /// than greyed out.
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
