#if os(iOS)
import AppDependencies
import Foundation
import Models
import Testing

public struct InertWeatherService: WeatherService {
    public init() {}
    public func forecast(at location: ApproximateLocation) async throws -> TankForecast {
        try await withCheckedThrowingContinuation { (_: CheckedContinuation<TankForecast, Error>) in }
    }
}

public struct UnimplementedWeatherService: WeatherService {
    public init() {}
    public func forecast(at location: ApproximateLocation) async throws -> TankForecast {
        Issue.record("WeatherService.forecast should not be called in this test")
        throw WeatherServiceError.unavailable
    }
}

/// An explicit denied answer for suites exercising the original layout.
public struct DeniedLocationService: LocationService {
    public init() {}
    public func authorizationStatus() async -> LocationAuthorization { .denied }
    public func requestWhenInUseAuthorization() async throws -> LocationAuthorization {
        Issue.record("The tank and Settings must never prompt for location")
        return .denied
    }
    public func approximateLocation() async throws -> ApproximateLocation {
        Issue.record("A denied location must never be read")
        throw LocationServiceError.notAuthorized
    }
}
#endif
