import Foundation

/// The tap-through URL that opens the app from a home-screen / lock-screen
/// widget. The widget views attach it via `.widgetURL`; the app receives it via
/// `.onOpenURL` and routes + records `widget_opened`.
///
/// Shape: `pixfin://widget?family=<kind>`. The `pixfin` scheme is registered in
/// the app target's `App/Info.plist` (`CFBundleURLTypes`) so the tap reliably
/// reaches the app's `onOpenURL`.
public enum WidgetDeepLink {

    static let scheme = "pixfin"
    static let host = "widget"
    static let familyQueryName = "family"

    /// The URL a widget of `family` opens. Built from components, so the force
    /// unwrap is over a statically-valid scheme/host/query.
    public static func url(family: WidgetFamilyKind) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.queryItems = [URLQueryItem(name: familyQueryName, value: family.rawValue)]
        return components.url!
    }

    /// The widget family a tap-through `url` came from, or `nil` if `url` isn't
    /// one of ours.
    public static func family(from url: URL) -> WidgetFamilyKind? {
        guard
            url.scheme == scheme,
            url.host == host,
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let raw = components.queryItems?.first(where: { $0.name == familyQueryName })?.value
        else { return nil }
        return WidgetFamilyKind(rawValue: raw)
    }
}
