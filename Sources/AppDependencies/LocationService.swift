// `#if os(iOS)`, not `#if canImport(CoreLocation)`: CoreLocation is available on
// watchOS too, so a capability check would compile this file into the watch app,
// whose bundle would then need `NSLocationWhenInUseUsageDescription` for an API
// it never calls. The phone asks for location; the wrist renders a synced
// snapshot. `HealthKitService` is guarded the same way for the same reason.
#if os(iOS)
import CoreLocation
import Dependencies
import Foundation

/// What iOS says about Pixfin's location access, collapsed to the four answers the
/// onboarding weather page acts on. "Allowed" is When In Use; Pixfin never asks for
/// Always, so an Always grant (from an older build of iOS or a profile) reads the same.
public enum LocationAuthorization: Sendable, Hashable {
    /// Never asked: the system prompt can still be shown.
    case notDetermined
    /// When In Use, precise or approximate. Approximate is enough for a forecast.
    case allowed
    /// Declined in the prompt or switched off in Settings. iOS will not show the prompt
    /// again, so the way back is Pixfin's page in iOS Settings.
    case denied
    /// Turned off by Screen Time or a device profile, which the reader may not be able to
    /// change themselves.
    case restricted
}

/// Why asking for location could not be done at all, as opposed to a reader declining.
public enum LocationServiceError: Error, Equatable, Sendable {
    /// Location Services are off for the whole device, so iOS shows its own "turn on
    /// Location Services" alert in place of Pixfin's prompt and never reports an answer.
    case servicesDisabled
    case notAuthorized
    case unavailable
}

/// Authorization and a single approximate fix for the phone's forecast. Never background
/// location, continuous updates or an Always request.
public struct ApproximateLocation: Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public protocol LocationService: Sendable {
    /// What iOS says now. Never presents anything.
    func authorizationStatus() async -> LocationAuthorization
    // Only an explicit ask may call `requestWhenInUseAuthorization`: the tour's weather page,
    // the weather switch and Location row in Settings, and the tank's diving buddy's
    // "Turn on weather" button. Nothing on the tank prompts on its own.
    /// Reads once, only after authorization. Never presents a permission prompt.
    func approximateLocation() async throws -> ApproximateLocation
    /// Presents the system When In Use prompt when the answer is still `.notDetermined`, and
    /// returns what the reader chose. Already decided, it presents nothing and returns the
    /// standing answer. Throws when the prompt cannot be shown at all.
    func requestWhenInUseAuthorization() async throws -> LocationAuthorization
}

// MARK: - Live

public struct LocationServiceImpl: LocationService {

    public init() {}

    @MainActor
    public func authorizationStatus() async -> LocationAuthorization {
        guard await Self.locationServicesEnabled() else { return .denied }
        return LocationAuthorization(CLLocationManager().authorizationStatus)
    }

    @MainActor
    public func approximateLocation() async throws -> ApproximateLocation {
        guard await Self.locationServicesEnabled() else { throw LocationServiceError.servicesDisabled }
        return try await approximateLocation(forWidget: false)
    }

    @MainActor
    package func approximateWidgetLocation() async throws -> ApproximateLocation {
        try await approximateLocation(forWidget: true)
    }

    @MainActor
    private func approximateLocation(forWidget: Bool) async throws -> ApproximateLocation {
        let request = ApproximateLocationRequest(forWidget: forWidget)
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { request.start($0) }
        } onCancel: {
            Task { @MainActor in request.cancel() }
        }
    }

    @MainActor
    public func requestWhenInUseAuthorization() async throws -> LocationAuthorization {
        guard await Self.locationServicesEnabled() else {
            throw LocationServiceError.servicesDisabled
        }
        let manager = CLLocationManager()
        let current = LocationAuthorization(manager.authorizationStatus)
        guard current == .notDetermined else { return current }
        return await withCheckedContinuation { continuation in
            LocationAuthorizationRequest(manager: manager, continuation: continuation).start()
        }
    }

    private static func locationServicesEnabled() async -> Bool {
        // This synchronous query can block. A detached task keeps it off the main
        // actor while managers and their delegate callbacks stay on the main thread.
        await Task.detached {
            CLLocationManager.locationServicesEnabled()
        }.value
    }
}

extension LocationAuthorization {

    init(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined:                            self = .notDetermined
        case .authorizedWhenInUse, .authorizedAlways:   self = .allowed
        case .denied:                                   self = .denied
        case .restricted:                               self = .restricted
        @unknown default:                               self = .denied
        }
    }
}

// Deliberately NOT `@MainActor`: `CLLocationManagerDelegate`'s requirements are
// `nonisolated`, and a main-actor-isolated class can't witness them. It is
// `@unchecked Sendable` instead - sound because the manager is created on the main
// thread, and Core Location calls its delegate on the thread the manager was made on.
private final class LocationAuthorizationRequest: NSObject, CLLocationManagerDelegate, @unchecked Sendable {

    private let manager: CLLocationManager
    private var continuation: CheckedContinuation<LocationAuthorization, Never>?
    // The manager holds its delegate weakly, so without a strong hold the request would
    // go the moment `start` returns and the answer would never arrive.
    private var selfRetain: LocationAuthorizationRequest?

    init(manager: CLLocationManager, continuation: CheckedContinuation<LocationAuthorization, Never>) {
        self.manager = manager
        self.continuation = continuation
        super.init()
    }

    func start() {
        selfRetain = self
        manager.delegate = self
        manager.requestWhenInUseAuthorization()
    }

    // Called once as the delegate is set, with the answer still `.notDetermined`, and
    // again once the reader has chosen; only a decided answer finishes the request.
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let answer = LocationAuthorization(manager.authorizationStatus)
        guard answer != .notDetermined else { return }
        MainActor.assumeIsolated {
            self.continuation?.resume(returning: answer)
            self.continuation = nil
            self.manager.delegate = nil
            self.selfRetain = nil
        }
    }
}

@MainActor
private final class ApproximateLocationRequest: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let forWidget: Bool
    private var continuation: CheckedContinuation<ApproximateLocation, Error>?
    private var timeout: Task<Void, Never>?
    private var selfRetain: ApproximateLocationRequest?
    private var cancelled = false

    init(forWidget: Bool) {
        self.forWidget = forWidget
        super.init()
    }

    private var isAuthorized: Bool {
        if forWidget { return manager.isAuthorizedForWidgetUpdates }
        return LocationAuthorization(manager.authorizationStatus) == .allowed
    }

    func start(_ continuation: CheckedContinuation<ApproximateLocation, Error>) {
        guard !cancelled else { continuation.resume(throwing: CancellationError()); return }
        guard isAuthorized else {
            continuation.resume(throwing: LocationServiceError.notAuthorized)
            return
        }
        self.continuation = continuation
        selfRetain = self
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        let timeoutDuration = Duration.seconds(forWidget ? 8 : 15)
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: timeoutDuration) } catch { return }
            self?.finish(.failure(LocationServiceError.unavailable))
        }
        manager.requestLocation()
    }

    func cancel() {
        cancelled = true
        finish(.failure(CancellationError()))
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last(where: { $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSinceNow) < 300 }) else {
            finish(.failure(LocationServiceError.unavailable))
            return
        }
        finish(.success(.init(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude)))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(.failure(error))
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if !isAuthorized {
            finish(.failure(LocationServiceError.notAuthorized))
        }
    }

    private func finish(_ result: Result<ApproximateLocation, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        timeout?.cancel()
        timeout = nil
        manager.delegate = nil
        continuation.resume(with: result)
        selfRetain = nil
    }
}

// MARK: - Mock

#if DEBUG
/// Location without Core Location, the live value on the simulator only: grants at once
/// with no system dialog, so a simulator build and the UI tests walk the onboarding weather page deterministically, as the HealthKit
/// and notification mocks do. With `uitest-deny-permissions` it answers `.denied` from the
/// start, which is the page's declined state. The raw key mirrors `UITestLaunchArgument`,
/// which this target can't import, so keep the strings in sync.
public final class MockLocationService: LocationService, @unchecked Sendable {

    private let lock = NSLock()
    private var granted = false

    public init() {}

    private var denies: Bool {
        UserDefaults.standard.bool(forKey: "uitest-deny-permissions")
    }

    public func authorizationStatus() async -> LocationAuthorization {
        if denies { return .denied }
        if let enabled = DebugWeatherSettings.load().isEnabled {
            return enabled ? .allowed : .denied
        }
        if UserDefaults.standard.string(forKey: "uitest-weather-condition") != nil { return .allowed }
        return lock.withLock { granted } ? .allowed : .notDetermined
    }

    public func approximateLocation() async throws -> ApproximateLocation {
        guard await authorizationStatus() == .allowed else { throw LocationServiceError.notAuthorized }
        return .init(latitude: 54.69, longitude: 25.28)
    }

    public func requestWhenInUseAuthorization() async throws -> LocationAuthorization {
        if denies { return .denied }
        if DebugWeatherSettings.load().isEnabled == false { return .denied }
        lock.withLock { granted = true }
        return .allowed
    }
}
#endif

extension DependencyValues {

    public var locationService: any LocationService & Sendable {
        get { self[LocationServiceKey.self] }
        set { self[LocationServiceKey.self] = newValue }
    }

    public enum LocationServiceKey: DependencyKey {
        // The mock only on the simulator, which has no real location to give a dev
        // build or the UI tests. A development build on a device asks Core Location,
        // so the weather sky there shows the reader's real permission and place.
        #if DEBUG && targetEnvironment(simulator)
        public static let liveValue: any LocationService & Sendable = MockLocationService()
        #else
        public static let liveValue: any LocationService & Sendable = LocationServiceImpl()
        #endif
    }
}
#endif
