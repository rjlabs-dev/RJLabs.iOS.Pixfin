#if os(iOS) && canImport(SnapshotTesting)
import ComposableArchitecture
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Onboarding

@MainActor
@Suite("OnboardingFeature snapshots")
struct OnboardingFeatureSnapshotTests {

    @Test("Snapshot every step in light + dark on iPhone and iPad")
    func everyStepInEveryConfiguration() {
        for step in OnboardingFeature.Step.allCases {
            for theme in Theme.allCases {
                for device in DeviceConfig.allCases {
                    let store = Store(
                        initialState: OnboardingFeature.State(startingOn: step),
                        reducer: { OnboardingFeature() }
                    )
                    let view = OnboardingView(store: store)
                        .preferredColorScheme(theme.colorScheme)
                    let host = UIHostingController(rootView: view)
                    host.overrideUserInterfaceStyle = theme.uiStyle

                    assertSnapshot(
                        of: host,
                        as: .image(
                            on: device.config,
                            traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                        ),
                        named: "\(step.label)-\(theme.label)-\(device.label)"
                    )
                }
            }
        }
    }

    private enum Theme: CaseIterable {
        case light, dark
        var colorScheme: ColorScheme { self == .light ? .light : .dark }
        var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
        var label: String { self == .light ? "light" : "dark" }
    }

    private enum DeviceConfig: CaseIterable {
        case iPhone, iPad
        var config: ViewImageConfig {
            switch self {
            case .iPhone: return .iPhone13Pro
            case .iPad:   return .iPadPro12_9
            }
        }
        var label: String {
            switch self {
            case .iPhone: return "iPhone"
            case .iPad:   return "iPad"
            }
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
