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

/// The offer sheet is the app's only paid surface outside the paywall, it
/// carries the densest copy in the feature across nine locales, and its CTA has
/// four distinct states - so it is the last screen that should have had no
/// visual coverage, which is what it had.
///
/// `MorphOfferScreenContent` was split out of `MorphOfferView` expressly so this
/// suite could render it at its natural height: the shipping view wraps it in a
/// `ScrollView`, which declines to declare an intrinsic size and would clip to a
/// viewport instead.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct MorphOfferFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    // The content view dispatches nothing - `.onLoad` lives on
                    // the outer `MorphOfferView` - but override both anyway, so
                    // a future `.task` on this view cannot buy something or
                    // mutate state between the first frame and the capture.
                    $0.morphPurchaseService = InertMorphPurchaseService()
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

    /// One per rendering the sheet actually has. The CTA's four states are the
    /// point of the set - three of them were unreachable in a baseline until the
    /// button grew a branch for each.
    enum Variant: String, CaseIterable, Sendable {
        /// The charged case: price loaded, both morphs in the selector. The
        /// person seeing it is somebody inside their grace - under the hard
        /// paywall nobody else is in the app without a subscription - and the
        /// sheet sells them the morph and nothing else: the "premium makes every
        /// morph free" line that used to sit under this CTA went with the rest of
        /// the in-app paywall routes.
        case priced
        /// Waiting on StoreKit. With nobody subscribed this is every open of the
        /// sheet, not a rare one - the price is a round trip made after the
        /// sheet is already on screen.
        case loading
        /// The fetch came back empty: retry CTA plus the line saying why. A
        /// product not yet live in App Store Connect renders exactly this.
        case unavailable
        /// An unspent credit, on a *running tank* - so this is also the one
        /// variant covering the tank register of the CTA and dismiss copy
        /// ("Use this look" / "Not now" rather than "Raise this one" / "Keep the
        /// standard look").
        case includedByCredit
        /// A subscriber: free, and captioned for the reason it is free rather
        /// than for a spent credit. That caption is now the whole of what
        /// separates this from `includedByCredit` - it used to be the absence of
        /// the subscription upsell as well, which no longer renders for anyone.
        case includedByPremium
        /// The way back off a morph, which is the one rendering with no morph in
        /// it: the species' own name and a single line where a variety has an
        /// origin badge and three facts, and a strip carrying a third circle
        /// that the other five never draw.
        case canonical

        var label: String { rawValue }

        var state: MorphOfferFeature.State {
            switch self {
            case .priced:
                var state = Self.make()
                state.productInfo = Self.price
                return state
            case .loading:
                // Neither a price nor a failure: the state between the sheet
                // appearing and StoreKit answering.
                return Self.make()
            case .unavailable:
                var state = Self.make()
                state.priceUnavailable = true
                return state
            case .includedByCredit:
                return Self.make(
                    entryPoint: .tank,
                    credit: PendingMorph(variantID: nil, transactionID: 1)
                )
            case .includedByPremium:
                return Self.make(entitlement: .lifetime)
            case .canonical:
                // Bought a morph and already taken it off, which is what keeps
                // the entry on the strip and opens the sheet on it.
                return Self.make(entryPoint: .tank, ownedVariantIDs: ["shubunkin"])
            }
        }

        private static let price = MorphProductInfo(
            displayPrice: "$0.99",
            price: 0.99,
            currencyCode: "USD"
        )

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
            credit: PendingMorph? = nil,
            entitlement: Entitlement = .notSubscribed,
            ownedVariantIDs: Set<String> = []
        ) -> MorphOfferFeature.State {
            MorphOfferFeature.State(
                species: goldfish,
                variants: morphs,
                entryPoint: entryPoint,
                ownedVariantIDs: ownedVariantIDs,
                pendingMorph: Shared(value: credit),
                entitlement: Shared(value: entitlement)
            )!
        }
    }
}
#endif
