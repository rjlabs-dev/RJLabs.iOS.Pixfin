//
//  PremiumGate.swift
//  Pixfin
//

import Foundation

/// The hard paywall's whole policy, in one place.
///
/// Pixfin sold itself freemium until the analytics said what the category
/// already knew: the free tier converted almost nobody. So premium is no longer
/// a set of gates scattered across the app - it is the door. A user either pays
/// or does not see the app, and the two questions that follow from that are the
/// only ones this type answers:
///
/// - **`hasRunningTank`** - is there a run the user must be let past to finish?
/// - **`allowsNewTank`** - may a tank begin?
///
/// Whether the paywall is actually *up* is not here, and deliberately: that
/// decision has a third answer this type cannot express - **hold**, for the
/// seconds on a fresh install before StoreKit has answered for the account. It
/// lives in one place, `TankNavigationStackFeature.State.evaluateHardGate`,
/// which is the gate.
///
/// **Nothing past the door is locked.** Anyone who can see the app has
/// everything: a user who is not paying either sits behind the paywall or is
/// seeing out a tank they already had running. So no surface draws a lock, a
/// premium badge or a route to a paywall - not even in the seconds before
/// StoreKit answers, when the gate is held and the app is drawn as it will be
/// once the answer lands. The per-surface gates that used to decide this one
/// screen at a time (a locked theme or journey card, a locked Gallery biome, the
/// free gallery cap, a locked Encyclopedia section) are gone, and so are the
/// premium flags on themes and journeys that drove them. The one place that
/// still asks about the subscription is starting a tank, below.
///
/// ## Grace
///
/// The one thing the door does not do is slam on a user mid-run. Pixfin has
/// forbidden mid-tank abandonment since v1 - *the run you are on is the run you
/// finish* - and a hard paywall that repossessed a creature somebody was four
/// days into raising would be exactly the punishment the app's first rule -
/// never punish the user - forbids.
/// So an existing user with an unfinished tank is let past, with **full**
/// access, until that tank is done with.
///
/// The gate is not asked again when that tank completes, which is what gives
/// the completion its moment: a tank that matures while the user is watching
/// does not blink into a paywall over its own celebration. The block arrives at
/// the next launch, or the moment they ask for another tank - whichever comes
/// first.
///
/// ## Why a new user can never award themselves grace
///
/// Grace is granted by an unfinished tank, and starting a tank requires premium
/// (`allowsNewTank`). So the only way to hold an unfinished tank without paying
/// is to have started it before this build, or to have lapsed mid-tank - both of
/// which are the cases grace exists for. The two rules close over each other;
/// neither is safe to relax alone.
public enum PremiumGate {

    /// Whether an unfinished tank is on the go - the fact that grants grace.
    ///
    /// A *completed* tank does not: it has been archived to the gallery and the
    /// run is over. What carries the user through the celebration is that the
    /// gate is not asked again until the next launch or the next tank.
    public static func hasRunningTank(_ currentTank: Tank?) -> Bool {
        guard let currentTank else { return false }
        return !currentTank.isCompleted
    }

    /// Whether a new tank may begin - the model rule plus the door.
    ///
    /// `Tank.allowsNewTank` still says whether the *current* tank is finished
    /// with; this adds that starting one is a premium act. Grace deliberately
    /// does **not** satisfy it: grace is permission to finish a run, not to
    /// begin another, and requirement 1.2 is exactly that the "Start a new tank"
    /// tap is where the door closes.
    public static func allowsNewTank(currentTank: Tank?, entitlement: Entitlement) -> Bool {
        Tank.allowsNewTank(currentTank: currentTank) && entitlement.isPremium
    }
}
