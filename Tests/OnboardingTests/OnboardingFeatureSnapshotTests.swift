#if os(iOS)
import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Onboarding

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct OnboardingFeatureSnapshotTests {

    @Test(arguments: OnboardingFeature.Step.allCases, Theme.allCases)
    func snapshot(step: OnboardingFeature.Step, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.healthKitService = InertHealthKitService()
                $0.notificationsService = InertNotificationsService()
                $0.analyticsService = InertAnalyticsService()
            } operation: {
                Store(
                    initialState: OnboardingFeature.State(startingOn: step),
                    reducer: { OnboardingFeature() }
                )
            }
            let host = UIHostingController(
                rootView: OnboardingView(store: store)
                    .preferredColorScheme(theme.colorScheme)
            )
            host.overrideUserInterfaceStyle = theme.uiStyle

            assertSnapshot(
                of: host,
                as: .image(
                    on: device.config,
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(step.label)-\(theme.label)-\(device.label)"
            )
        }
    }

}

extension OnboardingFeature.Step {
    fileprivate var label: String {
        switch self {
        case .concept:       return "concept"
        case .surface:       return "surface"
        case .depth:         return "depth"
        case .healthKit:     return "healthKit"
        case .notifications: return "notifications"
        }
    }
}

#endif
