//
//  StoreKitPurchasePresentation.swift
//  Pixfin
//
//  Created by Rokas on 20/09/2026.
//

import StoreKit

#if os(iOS)
import UIKit
#endif

extension Product {

    /// `purchase()`, told explicitly which scene to put Apple's payment sheet in.
    ///
    /// The scene-less `purchase()` has to work out a presentation context for
    /// itself, and when it cannot it reports `StoreKitError.userCancelled` - which
    /// from the app's side is indistinguishable from the buyer tapping Cancel.
    /// That is what the live funnel had been recording: every purchase attempt on
    /// an App Store build came back "cancelled" 51 to 685 ms after the tap, less
    /// time than the sheet takes to animate in, while the identical code against
    /// sandbox took 3 to 14 s and produced the only completed purchase on record.
    /// Both paywalls are themselves modal sheets, so the sheet StoreKit has to
    /// present is going over one that is already up, which is the case a guessed
    /// context is least likely to get right.
    ///
    /// `@MainActor` because both `purchase` overloads are, and because the scene
    /// can only be read there: `UIWindowScene` is not `Sendable`, so it must never
    /// leave the main actor. That is why this is a whole purchase call rather than
    /// a scene accessor the services could hold.
    @MainActor
    func purchaseConfirmingInActiveScene() async throws -> PurchaseResult {
        #if os(iOS)
        if let scene = Self.activePresentationScene() {
            return try await purchase(confirmIn: scene)
        }
        #endif
        // Nothing to present in, so no explicit context is available either. Fall
        // through to the old call rather than invent a failure of our own: if it
        // cannot present it reports `storeKitCancelled`, which is the signal that
        // says so. Also the only path on a platform with no UIKit scenes.
        return try await purchase()
    }

    #if os(iOS)
    /// The window scene Apple's sheet should be presented in.
    ///
    /// `foregroundInactive` counts as well as `foregroundActive`, deliberately: a
    /// scene mid-presentation of another modal reads as inactive, and a paywall
    /// sheet is exactly that. Anything backgrounded is skipped, because it cannot
    /// present at all, so this returns nil rather than handing StoreKit a scene
    /// that is guaranteed to fail.
    @MainActor
    private static func activePresentationScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
    }
    #endif
}
