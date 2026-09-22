#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Models
import Sharing
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import MorphOffer

/// The morph sheet carries the densest copy in the feature across nine locales -
/// a variety's name, its provenance badge, a blurb and three facts - so it is
/// the last screen that should have had no visual coverage, which is what it
/// had.
///
/// `MorphOfferScreenContent` was split out of `MorphOfferView` expressly so this
/// suite could render it at its natural height: the shipping view wraps it in a
/// `ScrollView`, which declines to declare an intrinsic size and would clip to a
/// viewport instead.
///
/// **The set shrank from six variants to three when the morph became free.**
/// Three of the six were CTA states that no longer exist - a loaded price, one
/// still being fetched, and one that would not load at all - and a fourth was a
/// morph made free by an unspent credit rather than by there being nothing to
/// charge. What is left is the two copy registers and the two bodies.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct MorphOfferFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    // The content view dispatches nothing - `.onLoad` lives on
                    // the outer `MorphOfferView` - but override anyway, so a
                    // future `.task` on this view cannot mutate state between
                    // the first frame and the capture.
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(initialState: variant.state, reducer: { MorphOfferFeature() })
                }
                let view = MorphOfferScreenContent(store: store)
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme).snapshotGlassDisabled()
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

    /// One per rendering the sheet actually has: the two copy registers, and the
    /// one body that draws no morph.
    enum Variant: String, CaseIterable, Sendable {
        /// The naming step. No creature exists yet, so the strip carries morphs
        /// only and the copy is in the raise register - "Raise this one" over
        /// "Keep the standard look".
        case namingStep
        /// A running tank, creature already wearing a morph. The strip gains the
        /// way back as its leading entry, and the copy switches to the recolour
        /// register - "Use this look" over "Not now".
        case runningTank
        /// The way back selected, which is the one rendering with no morph in
        /// it: the species' own name and its scientific name where a variety has
        /// a display name and an origin badge, and the canonical blurb and facts
        /// filling the slots a variety's fill.
        case canonical

        var label: String { rawValue }

        var state: MorphOfferFeature.State {
            switch self {
            case .namingStep:  Self.make()
            case .runningTank: Self.make(entryPoint: .tank, selecting: "shubunkin")
            case .canonical:   Self.make(entryPoint: .tank)
            }
        }

        /// Goldfish with both of its shipped morphs, so the selector strip has
        /// something to draw - a species with one shows none.
        private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
        private static let morphs = [
            CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
            CreatureVariant(id: "sarasa", speciesID: "goldfish"),
        ]

        /// Bang because the init is failable only on an empty roster, and this
        /// one is a constant two entries. An empty roster here would be a broken
        /// fixture, which is what a trap at construction should report.
        private static func make(
            entryPoint: MorphOfferEntryPoint = .creatureNaming,
            selecting appliedVariantID: String? = nil,
            entitlement: Entitlement = .notSubscribed
        ) -> MorphOfferFeature.State {
            MorphOfferFeature.State(
                species: goldfish,
                variants: morphs,
                entryPoint: entryPoint,
                selecting: appliedVariantID,
                entitlement: Shared(value: entitlement)
            )!
        }
    }
}
#endif
