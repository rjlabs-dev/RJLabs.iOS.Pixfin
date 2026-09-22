import Foundation

/// The five biome families, in the order every theme-grouped surface renders
/// them: the theme picker, the Encyclopedia's sections, the Gallery's
/// collection sections and the paywall's gradient strip all iterate
/// `allCases`, so they cannot disagree about the order.
///
/// **One surface names that order without iterating it.** The paywall's biomes
/// sentence (`Paywall.Benefit.Themes.Body`) sits right beside the gradient strip
/// as hand-written copy in all nine catalogs, so reordering the cases means
/// rewriting it by hand. It has drifted once already, listing the biomes in
/// release order next to bands in this one.
///
/// **Declaration order is display order, and it is a merchandising decision
/// rather than a shipping log.** The first four cases were declared in the
/// order they shipped, which left Amazon - the largest roster, and the one
/// carrying the animals that need no explaining - in the last slot. Across the
/// first eleven days of live traffic that slot took **zero** picker taps, as
/// did the fourth, while the second and third took every one. The tap ranking
/// was an exact copy of the list order, so nothing in it could separate
/// preference from position, and sorting by it would only have re-confirmed the
/// order that produced it. Amazon leads the paid biomes to break that tie on
/// purpose: if it now takes the top share, position was driving the whole
/// thing; if Tropical Reef holds from third, the interest is real. The one
/// piece of evidence pointing this way already is the Gallery, where Amazon
/// out-tapped Deep Sea from an even deeper position.
///
/// Read `paywall_viewed`'s `theme` before moving anything again - it is the
/// first build to record which biome actually gated the user, which is a
/// sharper question than which card got tapped.
///
/// **A new case appends to the end, which is the slot nobody taps.** Put it
/// where it deserves to sit rather than where the diff is smallest.
///
/// Raw values are frozen once a case ships: they are what archived `Tank` and
/// `GalleryRecord` values decode by, so a rename orphans them. Reordering is
/// free by comparison - `Codable` reads the raw value and never the position.
public enum SpeciesTheme: String, Hashable, Codable, Sendable, CaseIterable {

    /// The free tier's whole roster, and the only theme that is not premium.
    ///
    /// It leads on merchandising grounds rather than on mechanical ones now.
    /// `TankNavigationStackFeature` used to seed the picker with
    /// `allCases.first { !$0.isPremium }`, which made leading also mean
    /// "pre-picked" - the free biome chosen on the user's behalf, with its water
    /// already painted behind the cards, on the screen selling four paid ones.
    /// Nothing is preselected any more, so position is only position.
    case freshwater

    /// The flooded forest, the blackwater channel and the storm-fed main stem -
    /// the app's second non-ocean theme and its largest roster at eight.
    ///
    /// It is also where the angelfish belongs: *Pterophyllum scalare* is a South
    /// American cichlid that shares nothing but a name with the saltwater
    /// angelfishes, so it moved here from Tropical Reef as a biology correction
    /// rather than a reshuffle. Its `Species.id` is untouched, which is what
    /// makes the move safe - a theme is re-read from the catalog at render time,
    /// while the id is what archived tanks actually persist.
    case amazon

    case tropicalReef

    /// The managed Japanese countryside - paddy, irrigation channel, farm pond
    /// and mountain stream. The app's first **non-ocean** theme, and its most
    /// taxonomically varied: five animal classes against every other theme's
    /// one or two.
    case satoyama

    case deepSea

    public var isPremium: Bool {
        switch self {
        case .freshwater:
            return false
        case .tropicalReef, .deepSea, .satoyama, .amazon:
            return true
        }
    }

    /// Stable kebab-case identifier used as the `theme` parameter on analytics
    /// events (matches the `Journey.id` / `Species.id` kebab convention). Kept
    /// stable across releases so funnel queries comparing themes stay valid
    /// over time - including across a reorder like the one above, which is the
    /// whole reason the before/after read is answerable at all.
    public var analyticsName: String {
        switch self {
        case .freshwater:   "freshwater"
        case .tropicalReef: "tropical-reef"
        case .deepSea:      "deep-sea"
        case .satoyama:     "satoyama"
        case .amazon:       "amazon"
        }
    }
}
