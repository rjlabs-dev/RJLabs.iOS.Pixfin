#if os(iOS)
import Analytics
import AppDependencies
import AppTesting
import AudioServices
import ComposableArchitecture
import CreatureSimulation
import Foundation
import Models
import SharedUI
import Sharing
import Testing
import WeatherKit

@testable import Tank

@MainActor
struct TankWeatherTests {
    init() { uncheckedUseMainSerialExecutor = true }

    static let now = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_777_809_600)).addingTimeInterval(12 * 3600)
    static let forecast = MockWeatherService.forecast(condition: .clear, daylight: .day, now: now)
    private static let riverStormJourney = BundledJourneyRepository().journey(
        id: BundledJourneyRepository.JourneyID.riverStorm
    )!

    enum FetchState: CaseIterable, Sendable { case notAnswered, loaded, failed }

    @Test(arguments: [LocationAuthorization.notDetermined, .denied, .restricted, .allowed], FetchState.allCases)
    func layoutRule(authorization: LocationAuthorization, fetch: FetchState) {
        var state = Self.state()
        state.locationAuthorization = authorization
        state.forecast = fetch == .loaded ? Self.forecast : nil
        state.weatherUnavailable = fetch == .failed
        let allowed = authorization == .allowed
        // Success and failure share the sky layout; a fetch nobody has answered yet does not.
        #expect(state.showsSky == (allowed && fetch != .notAnswered))
        #expect(state.isWeatherUnavailable == (allowed && fetch == .failed))
        #expect(state.loadedForecast == (allowed && fetch == .loaded ? Self.forecast : nil))
        switch (allowed, fetch) {
        case (true, .loaded): #expect(state.weatherSky == .loaded(Self.forecast))
        case (true, .failed): #expect(state.weatherSky == .unavailable(updating: false))
        default: #expect(state.weatherSky == .none)
        }
        let viewed = TankFeature.tankViewedProperties(state: state)
        #expect(viewed[.hasSky] == .bool(state.showsSky))
        #expect(viewed[.weatherUnavailable] == .bool(state.isWeatherUnavailable))
        state.$currentTank.withLock { $0?.completedAt = Self.now }
        #expect(!state.showsSky)
        #expect(TankFeature.tankViewedProperties(state: state)[.weatherUnavailable] == .bool(false))
        state.$currentTank.withLock { $0 = nil }
        #expect(!state.showsSky)
    }

    /// The tour's hand-off curtain waits for this: the tank on screen with the sky it will keep,
    /// so nothing changes its sky or its light and dark after the bubbles clear.
    @Test("The tank has settled once it is on screen with its forecast in, failed, or not wanted",
          arguments: FetchState.allCases)
    func settledOnScreen(fetch: FetchState) {
        var state = Self.state()
        state.locationAuthorization = .allowed
        state.forecast = fetch == .loaded ? Self.forecast : nil
        state.weatherUnavailable = fetch == .failed
        state.isSceneVisible = false
        #expect(!state.isSettledOnScreen)
        state.isSceneVisible = true
        #expect(state.isSettledOnScreen == (fetch != .notAnswered))
        // No forecast wanted: nothing to wait for.
        state.$weatherEnabled.withLock { $0 = false }
        #expect(state.isSettledOnScreen)
    }

    @Test("A retry tap draws Updating… over the neutral sky, even once its forecast has arrived")
    func retryHoldsTheUnavailableSky() {
        var state = Self.unavailableState()
        state.isRetryingWeather = true
        #expect(state.weatherSky == .unavailable(updating: true))
        state.forecast = Self.forecast
        state.weatherUnavailable = false
        #expect(state.weatherSky == .unavailable(updating: true))
        #expect(state.loadedForecast == nil)
        state.isRetryingWeather = false
        #expect(state.weatherSky == .loaded(Self.forecast))
    }

    @Test("Weather turned off in Settings hides a loaded sky and keeps the original layout")
    func weatherOffHidesTheSky() {
        let state = Self.skyState()
        #expect(state.showsSky)
        state.$weatherEnabled.withLock { $0 = false }
        #expect(!state.showsSky)
        #expect(TankFeature.tankViewedProperties(state: state)[.hasSky] == .bool(false))
        state.$weatherEnabled.withLock { $0 = true }
        #expect(state.showsSky)
    }

    /// The flag can be on under River Storm: a tank restored from iCloud, or carried over
    /// an update. Neither gets a forecast's sky, weather audio or lightning over the storm.
    @Test("River Storm running keeps the sky off even with the weather flag on")
    func riverStormHidesTheSky() {
        let state = Self.skyState(journey: Self.riverStormJourney)
        #expect(state.weatherEnabled)
        #expect(!state.isWeatherWanted)
        #expect(!state.showsSky)
        #expect(state.loadedForecast == nil)
        #expect(state.desiredWeatherLoop == nil)
        #expect(!state.showsWeatherLightning)
        state.$currentTank.withLock { $0?.completedAt = Self.now }
        #expect(state.isWeatherWanted)
    }

    @Test("River Storm running: a refresh reads no permission, no location and no forecast")
    func riverStormNeverRefreshes() async {
        let recorder = RecordingAnalyticsProvider()
        let location = WeatherLocationStub(.allowed)
        let state = Self.state(journey: Self.riverStormJourney)
        let store = Self.store(state: state, location: location, recorder: recorder)
        await store.send(.refreshWeather)
        await store.finish()
        #expect(store.state.weatherRequestID == nil)
        #expect(location.checks.value == 0)
        #expect(location.reads.value == 0)
        #expect(await recorder.commands == [])
    }

    @Test("Weather turned off: a refresh reads no permission, no location and no forecast")
    func weatherOffNeverRefreshes() async {
        let recorder = RecordingAnalyticsProvider()
        let location = WeatherLocationStub(.allowed)
        let state = Self.state()
        state.$weatherEnabled.withLock { $0 = false }
        let store = Self.store(state: state, location: location, recorder: recorder)
        await store.send(.refreshWeather)
        await store.finish()
        #expect(store.state.weatherRequestID == nil)
        #expect(location.reads.value == 0)
        #expect(await recorder.commands == [])
    }

    @Test(arguments: [LocationAuthorization.notDetermined, .denied, .restricted])
    func noPermissionNeverReadsLocation(authorization: LocationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let location = WeatherLocationStub(authorization)
        let store = Self.store(location: location, clock: TestClock(), recorder: recorder)
        // The fast permission response can update shared weather while the send is asserted.
        _ = await store.withExhaustivity(.off(showSkippedAssertions: false)) {
            await store.send(.refreshWeather) {
                $0.weatherRequestSequence = 1
                $0.weatherRequestID = 1
            }
        }
        await store.receive(\.weatherAuthorizationResolved) {
            $0.locationAuthorization = authorization
            $0.weatherRequestID = nil
            $0.$weatherEnabled.withLock { $0 = false }
        }
        await store.finish()
        #expect(!store.state.showsSky)
        #expect(location.reads.value == 0)
        #expect(location.prompts.value == 0)
        #expect(await recorder.commands == [])
    }

    @Test("A fetch that succeeds draws the sky; one that fails twice draws the unavailable sky")
    func fetchOutcome() async {
        for fails in [false, true] {
            let clock = TestClock()
            let recorder = RecordingAnalyticsProvider()
            let location = WeatherLocationStub(.allowed)
            let service = WeatherStub(fails ? [.fail, .fail] : [.succeed(Self.forecast)])
            let store = Self.store(location: location, weather: service, clock: clock, recorder: recorder)
            await store.send(.refreshWeather) {
                $0.weatherRequestSequence = 1
                $0.weatherRequestID = 1
            }
            await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .allowed }
            if fails {
                // The quiet retry, about 2 s after the first failure.
                await clock.advance(by: .milliseconds(2_500))
            }
            await store.receive(\.forecastLoaded) {
                $0.weatherRequestID = nil
                $0.forecast = fails ? nil : Self.forecast
                $0.weatherUnavailable = fails
            }
            await store.finish()
            #expect(store.state.showsSky)
            #expect(store.state.isWeatherUnavailable == fails)
            #expect(location.reads.value == (fails ? 2 : 1))
            #expect(location.prompts.value == 0)
            #expect(service.requests.value == (fails ? 2 : 1))
            #expect(await recorder.commands == [])
        }
    }

    @Test("A first failure is retried quietly, and a retry that succeeds draws the sky")
    func quietRetrySucceeds() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let service = WeatherStub([.fail, .succeed(Self.forecast)])
        let store = Self.store(location: WeatherLocationStub(.allowed), weather: service, clock: clock, recorder: recorder)
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 1; $0.weatherRequestID = 1 }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .allowed }
        // Nothing counts as a failure before the quiet retry has had its turn.
        await clock.advance(by: .seconds(1))
        #expect(!store.state.isWeatherUnavailable)
        await clock.advance(by: .milliseconds(1_500))
        await store.receive(\.forecastLoaded) { $0.weatherRequestID = nil; $0.forecast = Self.forecast }
        await store.finish()
        #expect(store.state.weatherSky == .loaded(Self.forecast))
        #expect(service.requests.value == 2)
        #expect(await recorder.commands == [])
    }

    @Test("A location fix that fails twice draws the unavailable sky and never calls WeatherKit")
    func failedLocation() async {
        let clock = TestClock()
        let location = WeatherLocationStub(.allowed, fails: true)
        let store = Self.store(location: location, clock: clock)
        await store.send(.refreshWeather) {
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .allowed }
        await clock.advance(by: .milliseconds(2_500))
        await store.receive(\.forecastLoaded) { $0.weatherRequestID = nil; $0.weatherUnavailable = true }
        await store.finish()
        #expect(store.state.weatherSky == .unavailable(updating: false))
        #expect(location.reads.value == 2)
    }

    @Test("A request still unanswered after 8 s, quiet retry included, fails, keeping the old forecast only for the next request")
    func timeout() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        var state = Self.state()
        state.locationAuthorization = .allowed
        var stale = Self.forecast
        stale.fetchedAt = Self.now.addingTimeInterval(-TankForecast.cacheLifetime)
        state.forecast = stale
        let service = WeatherStub([.fail, .hang])
        let store = Self.store(state: state, location: WeatherLocationStub(.allowed), weather: service,
                               clock: clock, recorder: recorder)
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 1; $0.weatherRequestID = 1 }
        await store.receive(\.weatherAuthorizationResolved)
        await clock.advance(by: .seconds(7))
        #expect(store.state.loadedForecast == stale, "the old forecast stands while the request is still in time")
        await clock.advance(by: .seconds(1))
        await store.receive(\.weatherRequestTimedOut) {
            $0.weatherRequestID = nil
            $0.weatherUnavailable = true
        }
        await store.finish()
        #expect(store.state.weatherSky == .unavailable(updating: false))
        #expect(await recorder.commands == [])
    }

    @Test("Going to the background cancels the request and its timeout; the return fetches fresh")
    func backgroundCancelsTheRequest() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let service = WeatherStub([.hang, .succeed(Self.forecast)])
        let store = Self.store(location: WeatherLocationStub(.allowed), weather: service, clock: clock, recorder: recorder)
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 1; $0.weatherRequestID = 1 }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .allowed }
        await store.send(.appBackgrounded) { $0.weatherRequestID = nil }
        // Exhaustive: a timeout firing here would be an unreceived action.
        await clock.advance(by: .seconds(30))
        #expect(!store.state.showsSky, "nothing failed, so nothing reads as unavailable")
        // The return's re-probe.
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 2; $0.weatherRequestID = 2 }
        await store.receive(\.weatherAuthorizationResolved)
        await store.receive(\.forecastLoaded) { $0.weatherRequestID = nil; $0.forecast = Self.forecast }
        await store.finish()
        #expect(service.requests.value == 2)
        #expect(await recorder.commands == [])
    }

    @Test("Going to the background mid-retry abandons it without reporting a result")
    func backgroundAbandonsARetry() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let service = WeatherStub([.hang])
        let store = Self.store(state: Self.unavailableState(), location: WeatherLocationStub(.allowed),
                               weather: service, clock: clock, recorder: recorder)
        await store.send(.weatherRetryTapped) {
            $0.isRetryingWeather = true
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        await store.receive(\.weatherAuthorizationResolved)
        await store.send(.appBackgrounded) { $0.weatherRequestID = nil; $0.isRetryingWeather = false }
        await clock.advance(by: .seconds(30))
        await store.finish()
        #expect(store.state.weatherSky == .unavailable(updating: false))
        #expect(await recorder.commands == [])
    }

    /// The 30-minute floor every return from the background meets: a fresh forecast is kept
    /// and only permission is re-read.
    @Test(arguments: [0.0, 1799.0, 1800.0, 1801.0])
    func cacheBoundary(age: TimeInterval) async {
        let service = WeatherStub(.success(Self.forecast))
        var state = Self.state()
        state.locationAuthorization = .allowed
        var cached = Self.forecast
        cached.fetchedAt = Self.now.addingTimeInterval(-age)
        state.forecast = cached
        let store = Self.store(state: state, location: WeatherLocationStub(.allowed), weather: service)
        await store.send(.refreshWeather) {
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        if age < TankForecast.cacheLifetime {
            await store.receive(\.weatherAuthorizationResolved) { $0.weatherRequestID = nil }
        } else {
            await store.receive(\.weatherAuthorizationResolved)
            await store.receive(\.forecastLoaded) {
                $0.weatherRequestID = nil
                $0.forecast = Self.forecast
            }
        }
        await store.finish()
        #expect(service.requests.value == (age >= 1800 ? 1 : 0))
    }

    @Test("Losing location permission clears the sky and weather stays off until re-enabled")
    func authorizationChanges() async {
        let location = WeatherLocationStub(.denied)
        let service = WeatherStub(.success(Self.forecast))
        let store = Self.store(location: location, weather: service, clock: TestClock())
        _ = await store.withExhaustivity(.off(showSkippedAssertions: false)) {
            await store.send(.refreshWeather) { $0.weatherRequestSequence = 1; $0.weatherRequestID = 1 }
        }
        await store.receive(\.weatherAuthorizationResolved) {
            $0.locationAuthorization = .denied
            $0.weatherRequestID = nil
            $0.$weatherEnabled.withLock { $0 = false }
        }

        location.status.setValue(.allowed)
        await store.send(.refreshWeather)
        #expect(location.checks.value == 1)
        #expect(!store.state.showsSky)

        // Settings enables weather again and asks the tank to refresh.
        store.state.$weatherEnabled.withLock { $0 = true }
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 2; $0.weatherRequestID = 2 }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .allowed }
        await store.receive(\.forecastLoaded) { $0.forecast = Self.forecast; $0.weatherRequestID = nil }
        #expect(store.state.showsSky)

        location.status.setValue(.denied)
        _ = await store.withExhaustivity(.off(showSkippedAssertions: false)) {
            await store.send(.refreshWeather) { $0.weatherRequestSequence = 3; $0.weatherRequestID = 3 }
        }
        await store.receive(\.weatherAuthorizationResolved) {
            $0.locationAuthorization = .denied
            $0.forecast = nil
            $0.weatherRequestID = nil
            $0.$weatherEnabled.withLock { $0 = false }
        }
        await store.finish()
        #expect(!store.state.showsSky)
        #expect(service.requests.value == 1)
    }

    @Test("A failed refresh stops drawing the old forecast but keeps the sky layout, and an obsolete response cannot restore it")
    func staleFailureAndObsoleteResponse() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.skyState()
        state.showsForecast = true
        state.weatherRequestID = 2
        let store = Self.store(state: state, recorder: recorder)
        await store.send(.forecastLoaded(.success(Self.forecast), requestID: 1))
        await store.send(.forecastLoaded(.failure(WeatherServiceError.unavailable), requestID: 2)) {
            $0.weatherUnavailable = true
            $0.showsForecast = false
            $0.weatherRequestID = nil
            // The readout closing uncovers the tank.
            $0.diverTankWasInView = true
        }
        await store.send(.forecastLoaded(.success(Self.forecast), requestID: 1))
        await store.send(.weatherRequestTimedOut(requestID: 1))
        await store.finish()
        #expect(store.state.showsSky)
        #expect(store.state.weatherSky == .unavailable(updating: false))
        #expect(await recorder.commands == [])
    }

    /// Regression: a failure dropped the forecast, so the next request - the return from the
    /// background, after the app had been away a while - opened on "Weather unavailable" for
    /// the second it took to answer, then swapped in the weather.
    @Test("A request in flight after a failure draws the last forecast, or Updating… with none, never Weather unavailable")
    func requestAfterAFailureDrawsTheLastForecast() {
        var state = Self.unavailableState()
        state.forecast = Self.forecast
        #expect(state.weatherSky == .unavailable(updating: false))
        #expect(state.loadedForecast == nil)
        state.weatherRequestID = 1
        #expect(state.weatherSky == .loaded(Self.forecast))
        #expect(!state.isWeatherUnavailable)
        state.forecast = nil
        #expect(state.weatherSky == .unavailable(updating: true))
    }

    @Test("The return after a failure fetches past the 30-minute floor, drawing the last forecast until it answers")
    func returnAfterAFailureFetches() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        // Failed a moment ago, with a forecast from inside the 30 minutes left behind.
        var state = Self.unavailableState()
        var earlier = Self.forecast
        earlier.fetchedAt = Self.now.addingTimeInterval(-60)
        state.forecast = earlier
        let fresh = Self.forecast
        let service = WeatherStub([.fail, .succeed(fresh)])
        let store = Self.store(state: state, location: WeatherLocationStub(.allowed), weather: service,
                               clock: clock, recorder: recorder)
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 1; $0.weatherRequestID = 1 }
        await store.receive(\.weatherAuthorizationResolved)
        #expect(store.state.weatherSky == .loaded(earlier))
        await clock.advance(by: .milliseconds(2_500))
        await store.receive(\.forecastLoaded) {
            $0.weatherRequestID = nil
            $0.forecast = fresh
            $0.weatherUnavailable = false
        }
        await store.finish()
        #expect(store.state.weatherSky == .loaded(fresh))
        #expect(service.requests.value == 2)
        #expect(await recorder.commands == [])
    }

    @Test("A retry tap that fails again reports failure even with an old forecast kept")
    func retryTapFailsWithAKeptForecast() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        var state = Self.unavailableState()
        state.forecast = Self.forecast
        let service = WeatherStub([.fail, .fail])
        let store = Self.store(state: state, location: WeatherLocationStub(.allowed),
                               weather: service, clock: clock, recorder: recorder)
        await store.send(.weatherRetryTapped) {
            $0.isRetryingWeather = true
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        await store.receive(\.weatherAuthorizationResolved)
        await clock.advance(by: .milliseconds(500))
        await store.receive(\.weatherRetryMinimumElapsed) { $0.weatherRetryMinimumElapsed = true }
        await clock.advance(by: .seconds(2))
        await store.receive(\.forecastLoaded) {
            $0.weatherRequestID = nil
            $0.isRetryingWeather = false
            $0.weatherRetryMinimumElapsed = false
        }
        await store.receive(\.weatherRetryResolved)
        await store.finish()
        #expect(store.state.weatherSky == .unavailable(updating: false))
        #expect(await recorder.commands == [
            .track(.init(id: .tankWeatherRetryTapped, properties: [.succeeded: .bool(false)])),
        ])
    }

    @Test("A retry tap fetches past the 30-minute floor, holds Updating… for its minimum, and reports success")
    func retryTapSucceeds() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        // A failure a moment ago: within the 30 minutes, which a tap does not wait for.
        let service = WeatherStub([.succeed(Self.forecast)])
        let store = Self.store(state: Self.unavailableState(), location: WeatherLocationStub(.allowed),
                               weather: service, clock: clock, recorder: recorder)
        await store.send(.weatherRetryTapped) {
            $0.isRetryingWeather = true
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        await store.receive(\.weatherAuthorizationResolved)
        await store.receive(\.forecastLoaded) {
            $0.weatherRequestID = nil
            $0.forecast = Self.forecast
            $0.weatherUnavailable = false
        }
        // Answered at once, but the spinner stays up for its minimum.
        #expect(store.state.weatherSky == .unavailable(updating: true))
        await store.send(.weatherRetryTapped)
        await clock.advance(by: .milliseconds(500))
        await store.receive(\.weatherRetryMinimumElapsed) { $0.isRetryingWeather = false }
        await store.receive(\.weatherRetryResolved)
        await store.finish()
        #expect(store.state.weatherSky == .loaded(Self.forecast))
        #expect(service.requests.value == 1)
        #expect(await recorder.commands == [
            .track(.init(id: .tankWeatherRetryTapped, properties: [.succeeded: .bool(true)])),
        ])
    }

    @Test("A retry tap that fails again goes back to the unavailable sky, ignoring taps while it runs")
    func retryTapFails() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let service = WeatherStub([.fail, .fail])
        let store = Self.store(state: Self.unavailableState(), location: WeatherLocationStub(.allowed),
                               weather: service, clock: clock, recorder: recorder)
        await store.send(.weatherRetryTapped) {
            $0.isRetryingWeather = true
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        await store.receive(\.weatherAuthorizationResolved)
        // Ignored: no second request, no second spinner.
        await store.send(.weatherRetryTapped)
        await clock.advance(by: .milliseconds(500))
        // The spinner's minimum is up, but the request is still running.
        await store.receive(\.weatherRetryMinimumElapsed) { $0.weatherRetryMinimumElapsed = true }
        await clock.advance(by: .seconds(2))
        await store.receive(\.forecastLoaded) {
            $0.weatherRequestID = nil
            $0.isRetryingWeather = false
            $0.weatherRetryMinimumElapsed = false
        }
        await store.receive(\.weatherRetryResolved)
        await store.finish()
        #expect(store.state.weatherSky == .unavailable(updating: false))
        #expect(service.requests.value == 2)
        #expect(await recorder.commands == [
            .track(.init(id: .tankWeatherRetryTapped, properties: [.succeeded: .bool(false)])),
        ])
    }

    @Test("A retry tap is ignored unless the sky reads Weather unavailable")
    func retryTapNeedsTheUnavailableSky() async {
        let recorder = RecordingAnalyticsProvider()
        let location = WeatherLocationStub(.allowed)
        for state in [Self.state(), Self.skyState()] {
            let store = Self.store(state: state, location: location, recorder: recorder)
            await store.send(.weatherRetryTapped)
            await store.finish()
        }
        #expect(location.checks.value == 0)
        #expect(await recorder.commands == [])
    }

    @Test("A tab switch and midnight fetch nothing")
    func noFetchOnTabSwitchOrMidnight() async {
        let location = WeatherLocationStub(.allowed)
        var state = Self.state()
        state.locationAuthorization = .allowed
        let store = Self.store(state: state, location: location)
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.tabReappeared)
        await store.send(.dayChanged)
        await store.finish()
        #expect(store.state.weatherRequestSequence == 0)
        #expect(location.checks.value == 0)
        #expect(location.reads.value == 0)
    }

    /// Settings' switch reaches the tank as a refresh, through the app root.
    @Test("Turning weather on lets the next refresh fetch")
    func weatherTurnedOnFetches() async {
        let recorder = RecordingAnalyticsProvider()
        let state = Self.state()
        state.$weatherEnabled.withLock { $0 = false }
        let location = WeatherLocationStub(.allowed)
        let service = WeatherStub([.succeed(Self.forecast)])
        let store = Self.store(state: state, location: location, weather: service, clock: TestClock(), recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.refreshWeather)
        #expect(store.state.weatherRequestSequence == 0)
        #expect(location.checks.value == 0)
        store.state.$weatherEnabled.withLock { $0 = true }
        await store.send(.refreshWeather)
        await store.receive(\.weatherAuthorizationResolved)
        await store.receive(\.forecastLoaded)
        await store.finish()
        #expect(store.state.weatherSky == .loaded(Self.forecast))
        #expect(service.requests.value == 1)
        #expect(await recorder.commands == [])
    }

    @Test("The forecast sheet cannot open while weather is unavailable")
    func sheetStaysClosedWhileUnavailable() async {
        let recorder = RecordingAnalyticsProvider()
        for retrying in [false, true] {
            var state = Self.unavailableState()
            state.isRetryingWeather = retrying
            let store = Self.store(state: state, recorder: recorder)
            await store.send(.forecastTapped)
            await store.finish()
        }
        #expect(await recorder.commands == [])
    }

    @Test(arguments: SkyCondition.allCases)
    func noWeatherAudioOrThunderWhileUnavailable(condition: SkyCondition) {
        var state = Self.unavailableState()
        state.isForeground = true
        state.$soundEnabled.withLock { $0 = true }
        #expect(state.desiredWeatherLoop == nil)
        #expect(!state.showsWeatherLightning)
        #expect(!state.isThunderAudible)
        // A retry's forecast that arrived before the spinner came down is not drawn, or heard.
        state.isRetryingWeather = true
        state.forecast = MockWeatherService.forecast(condition: condition, daylight: .day, now: Self.now)
        state.weatherUnavailable = false
        #expect(state.desiredWeatherLoop == nil)
        #expect(!state.showsWeatherLightning)
        #expect(!state.isThunderAudible)
    }

    @Test("Readout presents the forecast and reports only the creature context")
    func forecastPresentationAndAnalytics() async {
        let state = Self.skyState()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.store(state: state, recorder: recorder)
        await store.send(.forecastTapped) { $0.showsForecast = true; $0.diverTankWasInView = false }
        await store.send(.forecastTapped)
        await store.send(.forecastClosed) { $0.showsForecast = false; $0.diverTankWasInView = true }
        await store.finish()
        #expect(await recorder.commands == [.track(.init(id: .tankForecastOpened, properties: state.creatureContext))])
        let legacy = Self.store(recorder: recorder)
        await legacy.send(.forecastTapped)
        await legacy.finish()
        #expect(!legacy.state.showsForecast)
    }

    @Test("The quick pills have no idle timer after arrival or a foreground return")
    func idleTankDoesNotHideQuickPills() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.store(state: Self.skyState(), clock: clock, recorder: recorder)
        await store.send(.foregroundChanged(true))
        await clock.advance(by: .seconds(30))
        // Exhaustivity catches both a visibility mutation and any delayed hide action.
        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("Closing the forecast or a root sheet leaves no controls timer running")
    func sheetDismissalKeepsQuickPillsAvailable() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let state = Self.skyState()
        let store = Self.store(state: state, clock: clock, recorder: recorder)
        await store.send(.forecastTapped) { $0.showsForecast = true; $0.diverTankWasInView = false }
        await store.send(.forecastClosed) { $0.showsForecast = false; $0.diverTankWasInView = true }
        await clock.advance(by: .seconds(30))
        await store.send(.externalPresentationChanged(true)) { $0.externallyCovered = true; $0.diverTankWasInView = false }
        await store.send(.externalPresentationChanged(false)) { $0.externallyCovered = false; $0.diverTankWasInView = true }
        await clock.advance(by: .seconds(30))
        await store.finish()
        #expect(await recorder.commands == [.track(.init(id: .tankForecastOpened, properties: state.creatureContext))])
    }

    @Test("A creature double tap still preserves a reaction that is already playing")
    func creatureDoubleTapStillReacts() async {
        var state = Self.skyState()
        state.simulation.activeReaction = .loop
        let recorder = RecordingAnalyticsProvider()
        let store = Self.store(state: state, recorder: recorder)
        // Dropped as a reaction, but still the reader's double tap, which the buddy then never
        // demonstrates.
        await store.send(.simulation(.creatureDoubleTapped)) {
            $0.$diverCreatureTouchesKnown.withLock { $0 = TankFeature.CreatureTouch.doubleTap.bit }
        }
        await store.finish()
        #expect(store.state.simulation.activeReaction == .loop)
        let commands = await recorder.commands
        #expect(commands.count == 1)
        if case let .track(event)? = commands.first { #expect(event.id == .tankCreatureDoubleTapped) }
        else { Issue.record("Expected the creature double-tap event") }
    }

    @Test("Water bounds set the swim centre, reject inverted bounds, and clear in the old layout")
    func waterBandInputs() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: CreatureSimulationFeature.State()) { CreatureSimulationFeature() } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await store.send(.sceneMidYChanged(400)) { $0.sceneMidY = 400 }
        await store.send(.waterBandChanged(top: 180, bottom: 600)) {
            $0.waterBand = 180...600; $0.bandCenterY = 390; $0.creatureVerticalOffset = 10
        }
        await store.send(.waterBandChanged(top: 600, bottom: 180))
        await store.send(.bandCenterChanged(nil)) {
            $0.waterBand = nil; $0.bandCenterY = nil; $0.creatureVerticalOffset = 0
        }
        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("Presentations over the sky layout still cover the tank")
    func presentationsCoverTheTank() {
        var state = Self.skyState()
        #expect(state.isTankUncovered)
        state.showsForecast = true; #expect(!state.isTankUncovered); state.showsForecast = false
        state.showsHealthAccessGuide = true; #expect(!state.isTankUncovered); state.showsHealthAccessGuide = false
        state.externallyCovered = true; #expect(!state.isTankUncovered)
    }

    @Test("Internal weather actions never report weather information")
    func untrackedActions() {
        let actions: [TankFeature.Action] = [.refreshWeather, .weatherAuthorizationResolved(.allowed, requestID: 1),
            .forecastLoaded(.success(Self.forecast), requestID: 1), .forecastLoaded(.failure(WeatherServiceError.unavailable), requestID: 1),
            .weatherRequestTimedOut(requestID: 1), .weatherRetryTapped, .weatherRetryMinimumElapsed, .appBackgrounded,
            .forecastClosed, .externalPresentationChanged(true)]
        for state in [Self.skyState(), Self.unavailableState()] {
            for action in actions { #expect(TankFeature.mapAnalytics(state: state, action: action) == []) }
        }
        // The retry's one event carries whether it worked, and nothing about the weather.
        #expect(TankFeature.mapAnalytics(state: Self.unavailableState(), action: .weatherRetryResolved(succeeded: true))
            == [.track(.init(id: .tankWeatherRetryTapped, properties: [.succeeded: .bool(true)]))])
    }

    static func state(journey: Journey? = nil) -> TankFeature.State {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        let journey = journey ?? BundledJourneyRepository().defaultJourney(for: species.theme)
        let tank = Tank(id: UUID(uuidString: "11111111-0000-0000-0000-000000000001")!, startedAt: now,
                        tankStartStepsSnapshot: 0, tankOrdinal: 1, companionSpecies: species,
                        journeyID: journey.id, growthSegmentsPerBar: max(1, species.stageCount - 1),
                        stepsSegmentsPerBar: journey.segmentsPerBar, companionName: "Goldie")
        var state = TankFeature.State(currentTank: Shared(value: tank), lifetimeSteps: Shared(value: 0),
            lifetimeTanksStarted: Shared(value: 1), galleryRecords: Shared(value: []), daysActive: Shared(value: []),
            reminderSchedule: Shared(value: []), soundEnabled: Shared(value: false), weatherEnabled: Shared(value: true), entitlement: Shared(value: .lifetime),
            dailyWalk: Shared(value: nil), dailyWalkGoal: Shared(value: 0),
            dailyWalkCheeredDay: Shared(value: 0), onboardingProfile: Shared(value: OnboardingProfile()))
        state.simulation.reduce(tank: tank, growthSegment: state.displayedGrowthSegment,
                                stepsSegment: state.displayedStepsSegment, journey: journey, reduceMotion: false)
        return state
    }

    @Test(arguments: SkyCondition.allCases, [false, true])
    func weatherAudioFollowsTheSky(condition: SkyCondition, soundOn: Bool) {
        var state = Self.skyState()
        state.forecast = MockWeatherService.forecast(condition: condition, daylight: .day, now: Self.now)
        state.$soundEnabled.withLock { $0 = soundOn }
        let expected: String? = switch condition {
        case .thunderstorm: AmbientAudioID.thunderstorm
        case .rain: AmbientAudioID.weatherRain
        default: nil
        }
        #expect(state.desiredWeatherLoop == (soundOn ? expected : nil))

        // Nobody looking, or no sky drawn, means no weather however wet the forecast.
        var hidden = state
        hidden.isSceneVisible = false
        #expect(hidden.desiredWeatherLoop == nil)
        var away = state
        away.isForeground = false
        #expect(away.desiredWeatherLoop == nil)
        var noSky = state
        noSky.locationAuthorization = .denied
        #expect(noSky.desiredWeatherLoop == nil)
    }

    @Test(arguments: SkyCondition.allCases)
    func thunderSoundsUnderAThunderstormSky(condition: SkyCondition) {
        var state = Self.skyState()
        state.forecast = MockWeatherService.forecast(condition: condition, daylight: .day, now: Self.now)
        state.$soundEnabled.withLock { $0 = true }
        let storm = condition == .thunderstorm
        #expect(state.showsWeatherLightning == storm)
        #expect(state.isThunderAudible == storm)

        // Off whenever the sky's lightning is not being drawn, or sound is off.
        let muted = state
        muted.$soundEnabled.withLock { $0 = false }
        #expect(!muted.isThunderAudible)
        var still = state
        still.reduceMotion = true
        #expect(!still.isThunderAudible)
        var away = state
        away.isForeground = false
        #expect(!away.isThunderAudible)
        var noSky = state
        noSky.locationAuthorization = .denied
        #expect(!noSky.isThunderAudible)
    }

    @Test
    func boltStaysInsideTheSky() {
        let size = CGSize(width: 402, height: WeatherSkyView.height)
        for slot in 0..<200 {
            let bounds = WeatherSkyLightning.bolt(slot: Double(slot), in: size).boundingRect
            #expect(bounds.minY >= 0)
            #expect(bounds.maxY <= size.height)
            #expect(bounds.minX > -40 && bounds.maxX < size.width + 40)
        }
    }

    @Test
    func weatherAudioStartsWithARainyForecastAndStopsWhenTheTankIsLeft() async {
        let recorder = RecordingAnalyticsProvider()
        let audio = RecordingAmbientAudioService()
        var initial = Self.state()
        initial.locationAuthorization = .allowed
        initial.isSceneVisible = true
        initial.chromeNow = Self.now
        initial.weatherRequestID = 1
        initial.$soundEnabled.withLock { $0 = true }
        let rain = MockWeatherService.forecast(condition: .rain, daylight: .day, now: Self.now)
        let store = Self.store(state: initial, recorder: recorder, audio: audio)

        await store.send(.forecastLoaded(.success(rain), requestID: 1)) {
            $0.weatherRequestID = nil
            $0.forecast = rain
            $0.weatherAudioLoop = AmbientAudioID.weatherRain
            $0.weatherAudioSequence = 1
        }
        await store.finish()
        await store.send(.sceneVisibilityChanged(false)) {
            $0.isSceneVisible = false
            $0.diverTankWasInView = false
            $0.simulation.reduce(visible: false)
            $0.weatherAudioLoop = nil
            $0.weatherAudioSequence = 2
        }
        await store.finish()
        #expect(await audio.calls == [.weather(AmbientAudioID.weatherRain), .weather(nil)])
        #expect(await recorder.commands == [])
    }

    static func unavailableState() -> TankFeature.State {
        var state = skyState()
        state.forecast = nil
        state.weatherUnavailable = true
        return state
    }

    static func skyState(journey: Journey? = nil) -> TankFeature.State {
        var state = state(journey: journey)
        state.locationAuthorization = .allowed; state.forecast = forecast
        state.isSceneVisible = true; state.chromeNow = now
        return state
    }

    static func store(state: TankFeature.State? = nil,
                      location: any LocationService = WeatherLocationStub(.denied),
                      weather: any AppDependencies.WeatherService = UnimplementedWeatherService(),
                      clock: any Clock<Duration> = ImmediateClock(),
                      recorder: RecordingAnalyticsProvider = RecordingAnalyticsProvider(),
                      audio: RecordingAmbientAudioService = RecordingAmbientAudioService()) -> TestStoreOf<TankFeature> {
        // Settled as the tank would have it: the diving buddy's note of whether the tank is in
        // view is caught up, so a test's first action does not record the view it started in.
        var initial = state ?? Self.state()
        initial.diverTankWasInView = initial.canAnimateScene && initial.isTankUncovered
        return TestStore(initialState: initial) { TankFeature() } withDependencies: {
            $0.locationService = location; $0.weatherService = weather
            $0.continuousClock = clock; $0.date.now = now
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.healthKitService = UnimplementedHealthKitService()
            $0.journeyRepository = BundledJourneyRepository()
            $0.variantRepository = BundledVariantRepository()
            $0.hapticsService = RecordingHapticsService()
            $0.soundEffectService = RecordingSoundEffectService()
            $0.ambientAudioService = audio
        }
    }
}

struct WeatherLocationStub: LocationService {
    let status: LockIsolated<LocationAuthorization>
    let reads = LockIsolated(0)
    let prompts = LockIsolated(0)
    let checks = LockIsolated(0)
    var fails = false
    init(_ status: LocationAuthorization, fails: Bool = false) { self.status = LockIsolated(status); self.fails = fails }
    func authorizationStatus() async -> LocationAuthorization {
        checks.withValue { $0 += 1 }
        return status.value
    }
    func approximateLocation() async throws -> ApproximateLocation {
        reads.withValue { $0 += 1 }
        if fails { throw LocationServiceError.servicesDisabled }
        return .init(latitude: 0, longitude: 0)
    }
    func requestWhenInUseAuthorization() async throws -> LocationAuthorization {
        prompts.withValue { $0 += 1 }; Issue.record("The tank must never request permission"); return status.value
    }
}

/// Answers each request with the next step, repeating the last one once they run out.
private struct WeatherStub: AppDependencies.WeatherService {
    enum Step: Sendable {
        case succeed(TankForecast)
        case fail
        /// Never answers on its own; only cancellation ends it.
        case hang
    }

    let steps: [Step]
    let requests = LockIsolated(0)
    init(_ steps: [Step]) { self.steps = steps }
    init(_ result: Result<TankForecast, Error>) {
        switch result {
        case let .success(forecast): self.steps = [.succeed(forecast)]
        case .failure: self.steps = [.fail]
        }
    }

    func forecast(at location: ApproximateLocation) async throws -> TankForecast {
        let index = requests.withValue { count in
            defer { count += 1 }
            return count
        }
        switch steps[min(index, steps.count - 1)] {
        case let .succeed(forecast): return forecast
        case .fail: throw WeatherServiceError.unavailable
        case .hang:
            try await Task.sleep(for: .seconds(3_600))
            throw CancellationError()
        }
    }
}
#endif
