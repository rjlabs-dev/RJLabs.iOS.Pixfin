import AppDependencies
import ComposableArchitecture
import Foundation
import Models

extension TankFeature {
    /// The whole fetch - permission, location fix and forecast, a quiet retry included -
    /// has to answer inside this, so a slow or offline service can neither hold the launch
    /// screen forever nor change the layout late.
    static let weatherRequestLimit: Duration = .seconds(8)
    /// How long a first failure waits before the one quiet retry.
    static let weatherQuietRetryDelay: Duration = .seconds(2)
    /// How long "Updating…" stays up after a tap, so a fast answer does not flicker.
    static let weatherRetryMinimum: Duration = .milliseconds(500)

    func refreshWeather(state: inout State) -> Effect<Action> {
        // Turned off in Settings: no location read and no forecast. Turning it back on
        // fetches straight away, through the app root.
        guard state.isWeatherWanted, state.phase == .active, state.weatherRequestID == nil else { return .none }
        state.weatherRequestSequence += 1
        let id = state.weatherRequestSequence
        state.weatherRequestID = id
        return .merge(
            .run { [locationService] send in
                let authorization = await locationService.authorizationStatus()
                try Task.checkCancellation()
                await send(.weatherAuthorizationResolved(authorization, requestID: id))
            }
            .cancellable(id: CancelID.weather, cancelInFlight: true),
            .run { [clock] send in
                try await clock.sleep(for: Self.weatherRequestLimit)
                await send(.weatherRequestTimedOut(requestID: id))
            }
            .cancellable(id: CancelID.weatherTimeout, cancelInFlight: true)
        )
    }

    /// Ends a retry tap once its request has answered and the spinner has been up for its
    /// minimum, whichever comes last.
    func finishWeatherRetryIfReady(state: inout State) -> Effect<Action> {
        guard state.isRetryingWeather, state.weatherRetryMinimumElapsed, state.weatherRequestID == nil
        else { return .none }
        state.isRetryingWeather = false
        state.weatherRetryMinimumElapsed = false
        return .send(.weatherRetryResolved(succeeded: state.forecast != nil && !state.weatherUnavailable))
    }

    /// A failed fetch. The sky turns neutral and offers a retry rather than show old
    /// weather, but the previous forecast is kept for the next request to draw while it
    /// runs, so a return from the background never opens on "Weather unavailable".
    private func markWeatherUnavailable(state: inout State) {
        state.weatherUnavailable = true
        state.showsForecast = false
    }

    func weatherAction(state: inout State, action: Action) -> Effect<Action>? {
        switch action {
        case .refreshWeather:
            return refreshWeather(state: &state)

        #if DEBUG
        case .debugWeatherChanged:
            // Drop the cache and supersede any older request so every picker change
            // wins immediately, even if weather was fetched less than 30 minutes ago.
            state.forecast = nil
            state.weatherUnavailable = false
            state.isRetryingWeather = false
            state.weatherRetryMinimumElapsed = false
            state.showsForecast = false
            state.weatherRequestID = nil
            let refresh = refreshWeather(state: &state)
            return .concatenate(
                .cancel(id: CancelID.weather),
                .cancel(id: CancelID.weatherRetryMinimum),
                refresh
            )
        #endif

        case let .weatherAuthorizationResolved(authorization, id):
            guard state.weatherRequestID == id else { return .none }
            state.locationAuthorization = authorization
            if authorization != .allowed {
                state.$weatherEnabled.withLock { $0 = false }
            }
            guard authorization == .allowed, state.isWeatherWanted, state.phase == .active else {
                state.forecast = nil
                state.weatherUnavailable = false
                state.showsForecast = false
                state.weatherRequestID = nil
                return .merge(.cancel(id: CancelID.weatherTimeout), finishWeatherRetryIfReady(state: &state))
            }
            // The 30-minute floor. A forecast a failure left behind never meets it, so a
            // retry tap, and the next return, always fetch.
            if let forecast = state.forecast, !state.weatherUnavailable, !forecast.isStale(at: now) {
                state.weatherRequestID = nil
                return .merge(.cancel(id: CancelID.weatherTimeout), finishWeatherRetryIfReady(state: &state))
            }
            return .run { [locationService, weatherService, clock] send in
                let fetch: @Sendable () async throws -> TankForecast = {
                    let location = try await locationService.approximateLocation()
                    return try await weatherService.forecast(at: location)
                }
                let result: Result<TankForecast, Error>
                do {
                    result = .success(try await fetch())
                } catch is CancellationError { return }
                catch {
                    // One quiet retry before anything counts as a failure, still inside
                    // the request's limit.
                    try await clock.sleep(for: Self.weatherQuietRetryDelay)
                    do {
                        result = .success(try await fetch())
                    } catch is CancellationError { return }
                    catch { result = .failure(error) }
                }
                try Task.checkCancellation()
                // Permission can change while a request is in flight.
                let authorization = await locationService.authorizationStatus()
                if authorization == .allowed {
                    await send(.forecastLoaded(result, requestID: id))
                } else {
                    await send(.weatherAuthorizationResolved(authorization, requestID: id))
                }
            }
            .cancellable(id: CancelID.weather, cancelInFlight: true)

        case let .forecastLoaded(result, id):
            guard state.weatherRequestID == id else { return .none }
            state.weatherRequestID = nil
            guard state.isWeatherWanted, state.locationAuthorization == .allowed, state.phase == .active else {
                return .merge(.cancel(id: CancelID.weatherTimeout), finishWeatherRetryIfReady(state: &state))
            }
            switch result {
            case let .success(forecast):
                state.forecast = forecast
                state.weatherUnavailable = false
            case .failure:
                markWeatherUnavailable(state: &state)
            }
            return .merge(.cancel(id: CancelID.weatherTimeout), finishWeatherRetryIfReady(state: &state))

        case let .weatherRequestTimedOut(id):
            guard state.weatherRequestID == id else { return .none }
            state.weatherRequestID = nil
            markWeatherUnavailable(state: &state)
            return .merge(.cancel(id: CancelID.weather), finishWeatherRetryIfReady(state: &state))

        case .weatherRetryTapped:
            guard state.weatherSky == .unavailable(updating: false) else { return .none }
            state.isRetryingWeather = true
            state.weatherRetryMinimumElapsed = false
            // Only offered with no request in flight (one in flight after a failure draws
            // the last forecast or "Updating…"), so the tap always starts its own.
            let refresh = refreshWeather(state: &state)
            return .merge(
                refresh,
                .run { [clock] send in
                    try await clock.sleep(for: Self.weatherRetryMinimum)
                    await send(.weatherRetryMinimumElapsed)
                }
                .cancellable(id: CancelID.weatherRetryMinimum, cancelInFlight: true)
            )

        case .weatherRetryMinimumElapsed:
            guard state.isRetryingWeather else { return .none }
            state.weatherRetryMinimumElapsed = true
            return finishWeatherRetryIfReady(state: &state)

        case .weatherRetryResolved:
            return .none

        case .appBackgrounded:
            // A suspended request would time out on the return and fail a fetch that was
            // fine, so it is dropped here and the return starts a fresh one. An abandoned
            // retry tap resolves nothing.
            state.weatherRequestID = nil
            state.isRetryingWeather = false
            state.weatherRetryMinimumElapsed = false
            return .merge(
                .cancel(id: CancelID.weather),
                .cancel(id: CancelID.weatherTimeout),
                .cancel(id: CancelID.weatherRetryMinimum)
            )

        case .forecastTapped:
            guard state.loadedForecast != nil else { return .none }
            state.showsForecast = true
            return .none

        case .forecastClosed:
            state.showsForecast = false
            return .none

        case let .externalPresentationChanged(covered):
            state.externallyCovered = covered
            return .none

        default: return nil
        }
    }
}
