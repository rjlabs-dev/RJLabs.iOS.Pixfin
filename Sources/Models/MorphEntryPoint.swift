import Foundation

/// Which surface a morph event happened on.
///
/// Carried so the three can be told apart in the funnel, which is the entire
/// question the tank button was built to answer: the naming step opens once
/// per tank and a tank runs about a fortnight, so a surface that converts even
/// weakly could still be most of the engagement. One merged count cannot say
/// that.
///
/// **It lives here, in `Models`, rather than beside the sheet it configures,
/// because the funnel is wider than the sheet.** Its three heads are emitted by
/// different feature targets - the naming step, the creature detail sheet
/// and a variety's encyclopedia entry. While the type lived there, the other two could only have
/// named their own surface as a bare string, which is the stringly-typed
/// duplicate of an enum that drifts the moment a fourth surface is added.
/// `Models` is the one target all three already depend on.
///
/// Same shape as `PaywallEntryPoint`, including the deliberate absence of a
/// default anywhere it is passed - a new surface must not be able to report
/// itself as an existing one by forgetting an argument.
public enum MorphEntryPoint: String, Hashable, Sendable {
    /// The naming step of the new-tank flow, before the tank exists.
    case creatureNaming = "creature_naming"
    /// The morph button that stood on a running tank until 2026-11-22. Nothing
    /// emits it any more; kept so the raw value is never handed to another
    /// surface, since older rows still read `tank`.
    case tank
    /// The colour row in a running tank's creature detail sheet, which took
    /// over from the tank's morph button.
    case creatureDetail = "creature_detail"
    /// A variety's encyclopedia entry, which routes to the Tank tab and opens
    /// the morph sheet over the tank it found there.
    ///
    /// A third value rather than folding into `.tank`, on the same argument
    /// that separated the first two: the encyclopedia is a *reading* surface
    /// reached from another tab, and whether reading about a variety makes
    /// anyone put it on their fish is exactly the question a merged count
    /// cannot answer. The copy the sheet takes there is the tank's - there is a
    /// creature swimming either way - so every branch in it pairs the two.
    case encyclopedia
}
