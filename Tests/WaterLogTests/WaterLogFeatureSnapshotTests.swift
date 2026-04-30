#if os(iOS)
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import WaterLog

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct WaterLogFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.hydrationRepository = InertHydrationRepository()
            } operation: {
                Store(
                    initialState: variant.state,
                    reducer: { WaterLogFeature() }
                )
            }
            let host = UIHostingController(
                rootView: WaterLogContent(store: store)
                    .modifier(SnapshotAlertOverlay(showing: variant == .errorAlert))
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
                named: "\(variant.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case empty
        case withTwoEntries
        case loading
        case errorAlert

        var state: WaterLogFeature.State {
            var state = WaterLogFeature.State()
            switch self {
            case .empty:
                break
            case .withTwoEntries:
                state.todaysEntries = [
                    HydrationEntry(id: Self.id1, loggedAt: Self.morning),
                    HydrationEntry(id: Self.id2, loggedAt: Self.noon),
                ]
            case .loading:
                state.isLoading = true
            case .errorAlert:
                state.errorAlert.alert = AlertState {
                    TextState(WaterLogFeature.errorTitle)
                } actions: {
                    ButtonState(role: .cancel, action: .ok) {
                        TextState(ErrorAlert.okTitle)
                    }
                } message: {
                    TextState(WaterLogFeature.logFailedMessage)
                }
            }
            return state
        }

        var label: String { rawValue }

        private static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        private static let id2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        private static let morning: Date = {
            var c = DateComponents()
            c.year = 2026; c.month = 4; c.day = 29
            c.hour = 8;    c.minute = 30
            return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
        }()

        private static let noon: Date = {
            var c = DateComponents()
            c.year = 2026; c.month = 4; c.day = 29
            c.hour = 12;   c.minute = 15
            return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
        }()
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

// MARK: - Synthetic alert overlay
//
// `.alert(_:)` renders via `UIAlertController` in a separate `UIWindow`,
// so `UIHostingController.snapshotView` can't capture it. The errorAlert
// variant draws its own approximation of the system alert card to give
// the snapshot something visible to baseline against.

private struct SnapshotAlertOverlay: ViewModifier {
    let showing: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        ZStack {
            content
            if showing {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                alertCard
            }
        }
    }

    private var alertCard: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                Text(WaterLogFeature.errorTitle)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(WaterLogFeature.logFailedMessage)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)

            Divider()

            Text(ErrorAlert.okTitle)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
        }
        .frame(width: 270)
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
    }
}

// MARK: - Inert dependency stub

private struct InertHydrationRepository: HydrationRepository {
    func entries(on date: Date) async throws -> [HydrationEntry] {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<[HydrationEntry], Error>) in
            // Suspends forever — defense-in-depth against any accidental
            // .task / .onAppear hook firing async work mid-snapshot.
        }
    }
    func add(on date: Date) async throws -> HydrationEntry {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<HydrationEntry, Error>) in }
    }
    func delete(id: UUID) async throws {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<Void, Error>) in }
    }
}
#endif
