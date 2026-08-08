#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Feedback

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct FeedbackFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshot(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in DeviceConfig.allCases {
                let store = withDependencies {
                    $0.mailComposeService = InertMailComposeService()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(
                        initialState: variant.state,
                        reducer: { FeedbackFeature() }
                    )
                }
                let host = UIHostingController(
                    rootView: FeedbackContent(store: store)
                        .modifier(SnapshotAlertOverlay(
                            showing: variant == .errorAlert,
                            title: FeedbackFeature.errorTitle,
                            message: FeedbackFeature.noMailMessage
                        ))
                        .snapshotLanguage(language)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                )
                host.overrideUserInterfaceStyle = theme.uiStyle

                assertSnapshot(
                    of: host,
                    as: .image(
                        on: device.config,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(variant.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case empty
        case typed
        case sending
        case errorAlert

        var state: FeedbackFeature.State {
            var state = FeedbackFeature.State()
            switch self {
            case .empty:
                break
            case .typed:
                state.message = "Love the app! One idea: it'd be great to log water from the Lock Screen."
            case .sending:
                state.message = "Love the app!"
                state.isSending = true
            case .errorAlert:
                state.errorAlert.alert = AlertState {
                    TextState(FeedbackFeature.errorTitle)
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        TextState(ErrorAlert.okTitle)
                    }
                } message: {
                    TextState(FeedbackFeature.noMailMessage)
                }
            }
            return state
        }

        var label: String { rawValue }
    }
}
#endif
