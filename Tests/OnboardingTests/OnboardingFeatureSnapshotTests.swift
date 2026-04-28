#if os(iOS)
import AppDependencies
import ComposableArchitecture
import Models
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

    enum Theme: String, CaseIterable, Sendable {
        case light, dark
        var colorScheme: ColorScheme { self == .light ? .light : .dark }
        var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
        var label: String { rawValue }
    }

    enum DeviceConfig: String, CaseIterable, Sendable {
        case iPhone, iPad
        var config: ViewImageConfig {
            switch self {
            case .iPhone: return .iPhone13Pro
            case .iPad:   return .iPadPro12_9
            }
        }
        var label: String { rawValue }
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

// MARK: - Inert dependency stubs

private struct InertHealthKitService: HealthKitService {
    func requestAuthorization() async throws -> Bool {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Bool, Error>) in
            // Suspends forever — defense-in-depth against any accidental
            // .task / .onAppear hook firing async work mid-snapshot.
        }
    }
    func isAuthorized() async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
}

private struct InertNotificationsService: NotificationsService {
    func requestAuthorization() async throws -> Bool {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Bool, Error>) in }
    }
    func isAuthorized() async -> Bool {
        await withCheckedContinuation { (_: CheckedContinuation<Bool, Never>) in }
    }
}
#endif
