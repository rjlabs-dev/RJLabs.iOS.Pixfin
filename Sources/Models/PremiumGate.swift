//
//  PremiumGate.swift
//  Pixfin
//

import Foundation

/// The hard paywall's whole policy, in one place.
///
/// Pixfin sold itself freemium until the analytics said what the category
/// already knew: the free tier converted almost nobody. So premium is no longer
/// a set of gates scattered across the app - it is the door. Past their free
/// tanks, a user either pays or does not see the app, and the questions that
/// follow from that are the only ones this type answers:
///
/// - **`hasRunningTank`** - is there a run the user must be let past to finish?
/// - **`isFreeTankDue`** - has this user started fewer than `freeTankCount` tanks, so the next is free?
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
/// does not blink into a paywall over its own celebration. "Start a new tank"
/// opens the new-tank flow for everybody: the reader chooses a biome, a scene and
/// a creature and names it, and the door is that name's confirm, so it opens on a
/// creature that is already theirs. A launch shuts it only on a tank kept there
/// (`NewTankDraft`): somebody who never got as far as naming one opens the app as
/// they left it.
///
/// ## The first two tanks are free
///
/// Since 2026-11-20 the tour no longer ends on the paywall: its reader goes
/// straight to the tank of the companion it chose, paying or not. Since
/// 2026-11-30 the second tank is free as well. So a user who has
/// started fewer than `freeTankCount` tanks (`isFreeTankDue`) is let through the
/// door and may start one, and the gate first closes at the third tank's naming
/// confirm, once the second is done - exactly where grace already ended.
///
/// ## Why a user can award themselves grace only once
///
/// Grace is granted by an unfinished tank, and starting a tank requires premium
/// (`allowsNewTank`) for everybody who has spent their free tanks. So the only ways
/// to hold an unfinished tank without paying are a free tank, a tank
/// started before the hard paywall, or a lapse mid-tank. The rules close over
/// each other; none is safe to relax alone.
///
/// ## A reinstall does not get its free tanks again
///
/// Deleting the app deletes the tank count with it, and CloudKit brings it back
/// only with iCloud on and only once the launch restore has answered. So each
/// free tank's use is also recorded in the Keychain, which outlives the app
/// (`firstTankStarted`, `secondTankStarted`), and a free tank is due only while
/// neither the count nor the Keychain says both were started.
public enum PremiumGate {

    /// How many tanks a user may start without a subscription.
    public static let freeTankCount = 2

    /// How many tanks this user has started, as far as the gate can tell: the count
    /// (`lifetimeTanksStarted`, which CloudKit restores on a reinstall) or the Keychain's
    /// record of the first two (which a reinstall keeps), whichever says more.
    public static func tanksStartedEver(tanksStarted: Int, firstTankStarted: Bool, secondTankStarted: Bool) -> Int {
        let recorded = secondTankStarted ? 2 : (firstTankStarted ? 1 : 0)
        return max(tanksStarted, recorded)
    }

    /// Whether an unfinished tank is on the go - the fact that grants grace.
    ///
    /// A *completed* tank does not: it has been archived to the gallery and the
    /// run is over. What carries the user through the celebration is that the
    /// gate is not asked again until the next launch or the next tank.
    public static func hasRunningTank(_ currentTank: Tank?) -> Bool {
        guard let currentTank else { return false }
        return !currentTank.isCompleted
    }

    /// Whether the tank this user starts next is a free one: no tank running, and fewer
    /// than `freeTankCount` started ever (`tanksStartedEver`).
    public static func isFreeTankDue(
        currentTank: Tank?,
        tanksStarted: Int,
        firstTankStarted: Bool,
        secondTankStarted: Bool
    ) -> Bool {
        Tank.allowsNewTank(currentTank: currentTank)
            && tanksStartedEver(
                tanksStarted: tanksStarted,
                firstTankStarted: firstTankStarted,
                secondTankStarted: secondTankStarted
            ) < freeTankCount
    }

    /// Whether the walk reminders may be queued - the app's only push.
    ///
    /// A reminder is the app asking somebody to come back to a tank, so it goes only to
    /// somebody the app is open to: a subscriber, a reader still on a running tank (a free
    /// one, or one under grace), or a reader with a free tank still to start (the tour sets
    /// its reminder before the tank exists). Past that, a reader who is not
    /// paying comes back to a paywall, and a push that sends them there is an ad for it.
    ///
    /// The schedule itself is kept: a reader who subscribes gets the reminders they set.
    public static func allowsWalkReminders(
        currentTank: Tank?,
        entitlement: Entitlement,
        tanksStarted: Int,
        firstTankStarted: Bool,
        secondTankStarted: Bool
    ) -> Bool {
        entitlement.isPremium
            || hasRunningTank(currentTank)
            || isFreeTankDue(
                currentTank: currentTank,
                tanksStarted: tanksStarted,
                firstTankStarted: firstTankStarted,
                secondTankStarted: secondTankStarted
            )
    }

    /// Whether a new tank may begin - the model rule plus the door.
    ///
    /// `Tank.allowsNewTank` still says whether the *current* tank is finished
    /// with; this adds that starting one is a premium act, except for the free
    /// tanks (`isFreeTankDue`). Grace deliberately does **not** satisfy
    /// it: grace is permission to finish a run, not to begin another, and the
    /// next tank's naming confirm is exactly where the door closes.
    public static func allowsNewTank(
        currentTank: Tank?,
        entitlement: Entitlement,
        tanksStarted: Int,
        firstTankStarted: Bool,
        secondTankStarted: Bool
    ) -> Bool {
        Tank.allowsNewTank(currentTank: currentTank)
            && (entitlement.isPremium || isFreeTankDue(
                currentTank: currentTank,
                tanksStarted: tanksStarted,
                firstTankStarted: firstTankStarted,
                secondTankStarted: secondTankStarted
            ))
    }
}
