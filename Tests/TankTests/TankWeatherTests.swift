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
import WalkReminders
import WeatherKit

@testable import Tank

@MainActor
struct TankWeatherTests {
    init() { uncheckedUseMainSerialExecutor = true }

    static let now = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_777_809_600)).addingTimeInterval(12 * 3600)
    static let forecast = MockWeatherService.forecast(condition: .clear, daylight: .day, now: now)

    @Test(arguments: [LocationAuthorization.notDetermined, .denied, .restricted, .allowed], [false, true])
    func layoutRule(authorization: LocationAuthorization, loaded: Bool) {
        var state = Self.state()
        state.locationAuthorization = authorization
        state.forecast = loaded ? Self.forecast : nil
        #expect(state.showsSky == (authorization == .allowed && loaded))
        #expect(TankFeature.tankViewedProperties(state: state)[.hasSky] == .bool(state.showsSky))
        state.$currentTank.withLock { $0?.completedAt = Self.now }
        #expect(!state.showsSky)
        state.$currentTank.withLock { $0 = nil }
        #expect(!state.showsSky)
    }

    @Test("Weather turned off in Settings hides a loaded sky and keeps the original layout")
    func weatherOffHidesTheSky() {
        var state = Self.skyState()
        #expect(state.showsSky)
        state.$weatherEnabled.withLock { $0 = false }
        #expect(!state.showsSky)
        #expect(TankFeature.tankViewedProperties(state: state)[.hasSky] == .bool(false))
        state.$weatherEnabled.withLock { $0 = true }
        #expect(state.showsSky)
    }

    @Test("Weather turned off: a refresh reads no permission, no location and no forecast")
    func weatherOffNeverRefreshes() async {
        let recorder = RecordingAnalyticsProvider()
        let location = WeatherLocationStub(.allowed)
        var state = Self.state()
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
        let store = Self.store(location: location, recorder: recorder)
        await store.send(.refreshWeather) {
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        await store.receive(\.weatherAuthorizationResolved) {
            $0.locationAuthorization = authorization
            $0.weatherRequestID = nil
        }
        await store.finish()
        #expect(!store.state.showsSky)
        #expect(location.reads.value == 0)
        #expect(location.prompts.value == 0)
        #expect(await recorder.commands == [])
    }

    @Test(arguments: [false, true])
    func fetchOutcome(fails: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let location = WeatherLocationStub(.allowed)
        let service = WeatherStub(fails ? .failure(WeatherServiceError.unavailable) : .success(Self.forecast))
        let store = Self.store(location: location, weather: service, recorder: recorder)
        await store.send(.refreshWeather) {
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .allowed }
        await store.receive(\.forecastLoaded) {
            $0.weatherRequestID = nil
            $0.forecast = fails ? nil : Self.forecast
        }
        await store.finish()
        #expect(store.state.showsSky == !fails)
        #expect(location.reads.value == 1)
        #expect(location.prompts.value == 0)
        #expect(service.requests.value == 1)
        #expect(await recorder.commands == [])
    }

    @Test("A location-fix failure keeps the original layout and never calls WeatherKit")
    func failedLocation() async {
        let location = WeatherLocationStub(.allowed, fails: true)
        let store = Self.store(location: location)
        await store.send(.refreshWeather) {
            $0.weatherRequestSequence = 1
            $0.weatherRequestID = 1
        }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .allowed }
        await store.receive(\.forecastLoaded) { $0.weatherRequestID = nil }
        await store.finish()
        #expect(!store.state.showsSky)
    }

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

    @Test("The foreground re-probe can grant access or revoke a cached sky without a relaunch")
    func authorizationChanges() async {
        let location = WeatherLocationStub(.denied)
        let service = WeatherStub(.success(Self.forecast))
        let store = Self.store(location: location, weather: service)
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 1; $0.weatherRequestID = 1 }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .denied; $0.weatherRequestID = nil }
        location.status.setValue(.allowed)
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 2; $0.weatherRequestID = 2 }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .allowed }
        await store.receive(\.forecastLoaded) { $0.forecast = Self.forecast; $0.weatherRequestID = nil }
        #expect(store.state.showsSky)
        location.status.setValue(.denied)
        await store.send(.refreshWeather) { $0.weatherRequestSequence = 3; $0.weatherRequestID = 3 }
        await store.receive(\.weatherAuthorizationResolved) { $0.locationAuthorization = .denied; $0.forecast = nil; $0.weatherRequestID = nil }
        await store.finish()
        #expect(!store.state.showsSky)
        #expect(service.requests.value == 1)
    }

    @Test("A failed stale refresh drops the sky, and an obsolete response cannot restore it")
    func staleFailureAndObsoleteResponse() async {
        var state = Self.state()
        state.locationAuthorization = .allowed
        state.forecast = Self.forecast
        state.weatherRequestID = 2
        let store = Self.store(state: state)
        await store.send(.forecastLoaded(.success(Self.forecast), requestID: 1))
        await store.send(.forecastLoaded(.failure(WeatherServiceError.unavailable), requestID: 2)) {
            $0.forecast = nil; $0.weatherRequestID = nil
        }
        await store.finish()
        #expect(!store.state.showsSky)
    }

    @Test("Readout presents the forecast and reports only the creature context")
    func forecastPresentationAndAnalytics() async {
        let state = Self.skyState()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.store(state: state, recorder: recorder)
        await store.send(.forecastTapped) { $0.showsForecast = true }
        await store.send(.forecastTapped)
        await store.send(.forecastClosed) { $0.showsForecast = false }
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
        await store.send(.forecastTapped) { $0.showsForecast = true }
        await store.send(.forecastClosed) { $0.showsForecast = false }
        await clock.advance(by: .seconds(30))
        await store.send(.externalPresentationChanged(true)) { $0.externallyCovered = true }
        await store.send(.externalPresentationChanged(false)) { $0.externallyCovered = false }
        await clock.advance(by: .seconds(30))
        await store.finish()
        #expect(await recorder.commands == [.track(.init(id: .tankForecastOpened, properties: state.creatureContext))])
    }

    @Test("A creature tap still preserves a reaction that is already playing")
    func creatureTapStillReacts() async {
        var state = Self.skyState()
        state.simulation.activeReaction = .loop
        let recorder = RecordingAnalyticsProvider()
        let store = Self.store(state: state, recorder: recorder)
        await store.send(.simulation(.creatureTapped))
        await store.finish()
        #expect(store.state.simulation.activeReaction == .loop)
        let commands = await recorder.commands
        #expect(commands.count == 1)
        if case let .track(event)? = commands.first { #expect(event.id == .tankCreatureTapped) }
        else { Issue.record("Expected the creature tap event") }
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

    @Test("Presentations still cover the tank while its quick pills remain mounted")
    func presentationsCoverTheTank() {
        var state = Self.skyState()
        #expect(state.isTankUncovered)
        state.showsForecast = true; #expect(!state.isTankUncovered); state.showsForecast = false
        state.isSharingForecastTank = true; #expect(!state.isTankUncovered); state.isSharingForecastTank = false
        state.showsHealthAccessGuide = true; #expect(!state.isTankUncovered); state.showsHealthAccessGuide = false
        state.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []), dailyWalkGoal: Shared(value: 0)); #expect(!state.isTankUncovered)
    }

    @Test("Internal weather actions never report weather information")
    func untrackedActions() {
        let state = Self.skyState()
        let actions: [TankFeature.Action] = [.refreshWeather, .weatherAuthorizationResolved(.allowed, requestID: 1),
            .forecastLoaded(.success(Self.forecast), requestID: 1), .forecastLoaded(.failure(WeatherServiceError.unavailable), requestID: 1),
            .forecastClosed, .forecastTankShareFinished, .externalPresentationChanged(true)]
        for action in actions { #expect(TankFeature.mapAnalytics(state: state, action: action) == []) }
    }

    static func state() -> TankFeature.State {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        let journey = BundledJourneyRepository().defaultJourney(for: species.theme)
        let tank = Tank(id: UUID(uuidString: "11111111-0000-0000-0000-000000000001")!, startedAt: now,
                        tankStartStepsSnapshot: 0, tankOrdinal: 1, companionSpecies: species,
                        journeyID: journey.id, growthSegmentsPerBar: max(1, species.stageCount - 1),
                        stepsSegmentsPerBar: journey.segmentsPerBar, companionName: "Goldie")
        var state = TankFeature.State(currentTank: Shared(value: tank), lifetimeSteps: Shared(value: 0),
            lifetimeTanksStarted: Shared(value: 1), galleryRecords: Shared(value: []), daysActive: Shared(value: []),
            reminderSchedule: Shared(value: []), soundEnabled: Shared(value: false), weatherEnabled: Shared(value: true), entitlement: Shared(value: .lifetime),
            subscriptionEnding: Shared(value: nil), dailyWalk: Shared(value: nil), dailyWalkGoal: Shared(value: 0),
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
        var muted = state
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
        await store.send(.sceneVisibilityChanged(false)) {
            $0.isSceneVisible = false
            $0.weatherAudioLoop = nil
            $0.weatherAudioSequence = 2
        }
        await store.finish()
        #expect(await audio.calls == [.weather(AmbientAudioID.weatherRain), .weather(nil)])
        #expect(await recorder.commands == [])
    }

    static func skyState() -> TankFeature.State {
        var state = state()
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
        TestStore(initialState: state ?? Self.state()) { TankFeature() } withDependencies: {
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
    var fails = false
    init(_ status: LocationAuthorization, fails: Bool = false) { self.status = LockIsolated(status); self.fails = fails }
    func authorizationStatus() async -> LocationAuthorization { status.value }
    func approximateLocation() async throws -> ApproximateLocation {
        reads.withValue { $0 += 1 }
        if fails { throw LocationServiceError.servicesDisabled }
        return .init(latitude: 0, longitude: 0)
    }
    func requestWhenInUseAuthorization() async throws -> LocationAuthorization {
        prompts.withValue { $0 += 1 }; Issue.record("The tank must never request permission"); return status.value
    }
}

private struct WeatherStub: AppDependencies.WeatherService {
    let result: Result<TankForecast, Error>
    let requests = LockIsolated(0)
    init(_ result: Result<TankForecast, Error>) { self.result = result }
    func forecast(at location: ApproximateLocation) async throws -> TankForecast {
        requests.withValue { $0 += 1 }
        return try result.get()
    }
}
#endif
