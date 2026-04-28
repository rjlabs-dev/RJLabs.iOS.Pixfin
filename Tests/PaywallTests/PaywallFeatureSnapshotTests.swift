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
            let host = UIHostingController(
                rootView: PaywallView(store: store)
                    .preferredColorScheme(theme.colorScheme)
            )
            host.overrideUserInterfaceStyle = theme.uiStyle
            host.sizingOptions = [.intrinsicContentSize]

            // Attach to a window so SwiftUI runs a full layout pass — without a window,
            // NavigationStack and ScrollView often produce truncated contentSize values.
            let window: UIWindow?
            if let scene = UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene {
                let w = UIWindow(windowScene: scene)
                w.frame = CGRect(x: 0, y: 0, width: device.width, height: 8000)
                w.overrideUserInterfaceStyle = theme.uiStyle
                w.rootViewController = host
                w.isHidden = false
                window = w
            } else {
                window = nil
            }
            _ = window // keep alive for the duration of the test iteration

            host.view.frame = CGRect(x: 0, y: 0, width: device.width, height: 8000)
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()

            let contentHeight = Self.measuredContentHeight(of: host) ?? device.fallbackHeight

            assertSnapshot(
                of: host,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    size: CGSize(width: device.width, height: contentHeight),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(variant.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    @MainActor
    private static func measuredContentHeight(of host: UIViewController) -> CGFloat? {
        var scrolls: [(scroll: UIScrollView, depth: Int)] = []
        collectScrollViews(in: host.view, depth: 0, into: &scrolls)

        // SwiftUI's NavigationStack inserts its own UIScrollView (for nav-bar collapse)
        // shallower in the tree than the actual PaywallView ScrollView. The horizontal
        // gallery strip is deeper but its contentSize is wider than tall. Picking the
        // deepest *vertical* scroll view reliably finds the real one regardless of how
        // SwiftUI/iOS evolves the navigation chrome.
        let verticals = scrolls.filter { entry in
            let s = entry.scroll
            return s.contentSize.height > 0
                && s.contentSize.height >= s.contentSize.width
        }
        if let deepest = verticals.max(by: { $0.depth < $1.depth }) {
            let scrollTopInHost = deepest.scroll.convert(CGPoint.zero, to: host.view).y
            return ceil(scrollTopInHost + deepest.scroll.contentSize.height)
        }

        // Fallback: ask UIKit for the natural content size of the host's view.
        let fit = host.view.systemLayoutSizeFitting(
            UIView.layoutFittingCompressedSize,
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return fit.height > 0 ? ceil(fit.height) : nil
    }

    @MainActor
    private static func collectScrollViews(
        in view: UIView,
        depth: Int,
        into result: inout [(scroll: UIScrollView, depth: Int)]
    ) {
        if let scroll = view as? UIScrollView {
            result.append((scroll, depth))
        }
        for subview in view.subviews {
            collectScrollViews(in: subview, depth: depth + 1, into: &result)
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case `default`
        case lifetimeSelected
        case withError
        case withRestoreMessage

        var state: PaywallFeature.State {
            var state = PaywallFeature.State()
            switch self {
            case .default:
                break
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
        var fallbackHeight: CGFloat {
            switch self {
            case .iPhone: return 844
            case .iPad:   return 1366
            }
        }
        var label: String { rawValue }
    }
}

private struct InertSubscriptionService: SubscriptionService {

    func currentEntitlement() async -> Entitlement {
        await withCheckedContinuation { (_: CheckedContinuation<Entitlement, Never>) in
            // Suspends forever — snapshot tests must not let .task mutate state
            // mid-render or capture a frame between init and entitlementResolved.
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
