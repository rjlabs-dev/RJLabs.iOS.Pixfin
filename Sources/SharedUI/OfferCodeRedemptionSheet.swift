// `#if os(iOS)` rather than `#if canImport(StoreKit)`: StoreKit imports on
// watchOS too, but the redemption sheet is unavailable there, so a capability
// check would compile this into the watch build and fail on the modifier.
#if os(iOS)
import StoreKit
import SwiftUI

extension View {

    /// Apple's offer-code redemption sheet, presented while `isRequested` is true.
    /// `onDismiss` runs once when the sheet closes, whether or not a code went
    /// through.
    ///
    /// Bridged through local state rather than bound straight to a store, the way
    /// Settings bridged Apple's manage-subscriptions sheet while it had one. That
    /// StoreKit modifier read its binding off the main thread, which trips
    /// Perception's main-thread check when the binding reaches into a TCA store, and
    /// this is the same kind of nonisolated StoreKit modifier. The reducer keeps the
    /// intent flag and is told when the sheet has gone; the bridge costs nothing if
    /// it turns out not to be needed.
    ///
    /// The sheet reports nothing about what happened inside it. A redeemed code's
    /// transaction arrives through `Transaction.updates`, so a caller that has to
    /// react to a redemption re-reads the entitlement in `onDismiss`.
    public func offerCodeRedemptionSheet(
        isRequested: Bool,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(OfferCodeRedemptionSheet(isRequested: isRequested, onDismiss: onDismiss))
    }
}

private struct OfferCodeRedemptionSheet: ViewModifier {

    @State private var isPresented = false
    private let isRequested: Bool
    private let onDismiss: () -> Void

    init(isRequested: Bool, onDismiss: @escaping () -> Void) {
        self.isRequested = isRequested
        self.onDismiss = onDismiss
    }

    func body(content: Content) -> some View {
        content
            // The iOS 16 form, on purpose. iOS 27 adds
            // `offerCodeRedemption(options:isPresented:onCompletion:)`, which hands
            // the transaction back the way a purchase does - and with it the job of
            // finishing that transaction, which this app gives to its one
            // `Transaction.updates` listener. Adopting it belongs with a deployment
            // target of 27 and a change to that listener, not with a swap of one
            // modifier for another.
            .offerCodeRedemption(isPresented: $isPresented)
            .onChange(of: isRequested) { _, requested in
                isPresented = requested
            }
            .onChange(of: isPresented) { _, presented in
                if !presented, isRequested {
                    onDismiss()
                }
            }
    }
}

#endif
