import AppDependencies
import ComposableArchitecture
import Foundation
import Models

extension TankFeature {
    func refreshWeather(state: inout State) -> Effect<Action> {
        // Turned off in Settings: no location read and no forecast. Turning it back on is
        // seen on the next return to the tab, which refreshes.
        guard state.weatherEnabled, state.phase == .active, state.weatherRequestID == nil else { return .none }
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
            // Bound the entire permission/location/forecast pipeline. A slow or offline
            // service must not hold the launch screen forever, nor change its layout late.
            .run { [clock] send in
                try await clock.sleep(for: .seconds(8))
                await send(.weatherRequestTimedOut(requestID: id))
            }
            .cancellable(id: CancelID.weatherTimeout, cancelInFlight: true)
        )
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
            state.showsForecast = false
            state.weatherRequestID = nil
            let refresh = refreshWeather(state: &state)
            return .concatenate(.cancel(id: CancelID.weather), refresh)
        #endif

        case let .weatherAuthorizationResolved(authorization, id):
            guard state.weatherRequestID == id else { return .none }
            state.locationAuthorization = authorization
            if authorization != .allowed {
                state.$weatherEnabled.withLock { $0 = false }
            }
            guard authorization == .allowed, state.weatherEnabled, state.phase == .active else {
                state.forecast = nil
                state.showsForecast = false
                state.weatherRequestID = nil
                return .cancel(id: CancelID.weatherTimeout)
            }
            if let forecast = state.forecast, !forecast.isStale(at: now) {
                state.weatherRequestID = nil
                return .cancel(id: CancelID.weatherTimeout)
            }
            return .run { [locationService, weatherService] send in
                let result: Result<TankForecast, Error>
                do {
                    let location = try await locationService.approximateLocation()
                    result = .success(try await weatherService.forecast(at: location))
                } catch is CancellationError { return }
                catch { result = .failure(error) }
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
            guard state.weatherEnabled, state.locationAuthorization == .allowed, state.phase == .active else {
                return .cancel(id: CancelID.weatherTimeout)
            }
            switch result {
            case let .success(forecast): state.forecast = forecast
            case .failure:
                state.forecast = nil
                state.showsForecast = false
            }
            return .cancel(id: CancelID.weatherTimeout)

        case let .weatherRequestTimedOut(id):
            guard state.weatherRequestID == id else { return .none }
            state.weatherRequestID = nil
            state.forecast = nil
            state.showsForecast = false
            return .cancel(id: CancelID.weather)

        case .forecastTapped:
            guard state.showsSky else { return .none }
            state.showsForecast = true
            return .none

        case .forecastClosed:
            state.showsForecast = false
            return .none

        case let .externalPresentationChanged(covered):
            state.externallyCovered = covered
            return .none

        case .forecastTankShareFinished:
            state.isSharingForecastTank = false
            return .none

        default: return nil
        }
    }
}
