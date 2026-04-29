#if os(iOS)
import AppDependencies
import ComposableArchitecture
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Paywall

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct PaywallFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.subscriptionService = InertSubscriptionService()
            } operation: {
                Store(
                    initialState: variant.state,
                    reducer: { PaywallFeature() }
                )
            }
            let view = PaywallScreenContent(store: store)
                .frame(width: device.width)
                .background(.background)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(variant.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case `default`
        case monthlySelected
        case lifetimeSelected
        case withError
        case withRestoreMessage

        var state: PaywallFeature.State {
            var state = PaywallFeature.State()
            switch self {
            case .default:
                // Yearly is the default selectedPlan per PaywallFeature.State.init,
                // so this variant covers the most common entry-state.
                break
            case .monthlySelected:
                state.selectedPlan = .monthly
            case .lifetimeSelected:
                state.selectedPlan = .lifetime
            case .withError:
                state.errorMessage = PaywallFeature.purchaseFailedMessage
            case .withRestoreMessage:
                state.restoreMessage = PaywallFeature.restoreNothingToRestoreMessage
            }
            return state
        }

        var label: String { rawValue }
    }

    enum Theme: String, CaseIterable, Sendable {
        case light, dark
        var colorScheme: ColorScheme { self == .light ? .light : .dark }
        var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
        var label: String { rawValue }
    }

    enum DeviceConfig: String, CaseIterable, Sendable {
        case iPhone, iPad
        var width: CGFloat {
            switch self {
            case .iPhone: return 390   // iPhone 13 Pro
            case .iPad:   return 1024  // iPad Pro 12.9 portrait
            }
        }
        var label: String { rawValue }
    }
}

private struct InertSubscriptionService: SubscriptionService {

    func currentEntitlement() async -> Entitlement {
        await withCheckedContinuation { (_: CheckedContinuation<Entitlement, Never>) in
            // Suspends forever — the snapshot view (PaywallScreenContent) doesn't
            // trigger the .task hook anyway, but keep the override defensive.
        }
    }

    func refreshEntitlements() async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }

    func restorePurchases() async throws -> Entitlement {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Entitlement, Error>) in }
    }
}
#endif
