import ComposableArchitecture
import Foundation
import SharedUI
#if os(iOS)
import UIKit
#endif

public enum HomeScreenQuickAction {
    public static let giftType = "app.rjlabs.pixfin.gift"
}

/// Dynamic shortcuts follow StoreKit's entitlement, including purchases and restores.
struct HomeScreenQuickActionService: Sendable {
    var setGiftVisible: @Sendable (Bool) async -> Void
}

extension HomeScreenQuickActionService: DependencyKey {
    static let liveValue = Self { visible in
        #if os(iOS)
        await MainActor.run {
            var items = UIApplication.shared.shortcutItems ?? []
            items.removeAll { $0.type == HomeScreenQuickAction.giftType }
            if visible {
                items.append(UIApplicationShortcutItem(
                    type: HomeScreenQuickAction.giftType,
                    localizedTitle: String(localized: "HomeScreen.Gift.Title", bundle: .sharedUI),
                    localizedSubtitle: String(localized: "HomeScreen.Gift.Subtitle", bundle: .sharedUI),
                    icon: UIApplicationShortcutIcon(systemImageName: "exclamationmark.triangle.fill"),
                    userInfo: nil
                ))
            }
            UIApplication.shared.shortcutItems = items
        }
        #endif
    }

    static let testValue = Self { _ in }
}

extension DependencyValues {
    var homeScreenQuickActionService: HomeScreenQuickActionService {
        get { self[HomeScreenQuickActionService.self] }
        set { self[HomeScreenQuickActionService.self] = newValue }
    }
}
