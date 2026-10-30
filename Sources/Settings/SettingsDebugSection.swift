#if DEBUG
import AppDependencies
import ComposableArchitecture
import Models
import SharedUI
import SwiftUI

/// Development-only controls for tank progress and the weather preview.
///
/// A DEBUG build reads Health from an in-memory mock that holds no steps until something puts
/// them there, so a tank in one never moves on its own. Each row hands its request to the app
/// root (`SettingsFeature.Delegate`), which owns the tank and the HealthKit coordinator. The
/// steps go through that coordinator the way an observer delivery does, so the tank takes them
/// exactly as it takes a real walk: off screen it holds, and the bar travels, stage-ups and all,
/// when you go back to it.
///
/// Every label is `verbatim`. None of this ships, so none of it belongs in the String Catalog,
/// where the build would pick it up to be translated into eight languages.
struct SettingsDebugSection: View {

    let store: StoreOf<SettingsFeature>
    @Dependency(\.journeyRepository) private var journeyRepository

    /// The tank and its steps, which the state reads for the widgets at the top of the screen.
    /// Here they only decide which rows can act and show the count the add-steps row moves.
    private var tank: Tank? { store.currentTank }
    private var steps: Int { store.currentLifetimeSteps }

    var body: some View {
        SettingsSection(header: Text(verbatim: "Debug")) {
            SettingsRow(
                icon: "arrow.counterclockwise",
                title: Text(verbatim: "Reset the tank"),
                onTap: { store.send(.debugResetTankTapped) }
            )
            .debugRowEnabled(tank != nil)
            .accessibilityIdentifier(AccessibilityID.Settings.debugResetTank)

            SettingsRow(
                icon: "figure.walk",
                title: Text(verbatim: "Add \(SettingsFeature.debugStepsPerTap.formatted()) steps"),
                onTap: { store.send(.debugAddStepsTapped) }
            ) {
                // The tank's steps, so a tap shows it landed without going back to the tank.
                if tank != nil {
                    Text(steps, format: .number)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .debugRowEnabled(isRunning)
            .accessibilityIdentifier(AccessibilityID.Settings.debugAddSteps)

            SettingsRow(
                icon: "flag.checkered",
                title: Text(verbatim: "Finish the tank"),
                onTap: { store.send(.debugFinishTankTapped) }
            )
            .debugRowEnabled(isRunning)
            .accessibilityIdentifier(AccessibilityID.Settings.debugFinishTank)

            if let tank {
                let journeys = journeyRepository.journeys(in: tank.companionSpecies.theme)
                DebugPickerRow(
                    icon: "paintpalette",
                    title: "Tank theme",
                    selection: Binding(
                        get: {
                            journeys.contains { $0.id == tank.journeyID }
                                ? tank.journeyID
                                : journeyRepository.defaultJourney(for: tank.companionSpecies.theme).id
                        },
                        set: { store.send(.debugJourneySelected($0)) }
                    ),
                    options: journeys.map(\.id),
                    name: { id in
                        Text(LocalizedStringKey(journeys.first { $0.id == id }?.displayNameKey ?? id),
                             bundle: .sharedUI)
                    }
                )
                .debugRowEnabled(isRunning)
                .accessibilityIdentifier(AccessibilityID.Settings.debugTankTheme)
            }

            Toggle(isOn: Binding(
                get: { store.debugWeatherEnabled },
                set: { store.send(.debugWeatherEnabledChanged($0)) }
            )) {
                HStack(spacing: 16) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    Text(verbatim: "Weather on tank")
                        .font(.body)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .accessibilityIdentifier(AccessibilityID.Settings.debugWeatherEnabled)

            DebugPickerRow(
                icon: "clock",
                title: "Time of day",
                selection: Binding(
                    get: { store.debugWeather.daylight },
                    set: { store.send(.debugWeatherTimeSelected($0)) }
                ),
                options: TankForecast.Daylight.allCases,
                name: { Text(verbatim: $0.debugName) }
            )
            .debugRowEnabled(store.debugWeatherEnabled)
            .accessibilityIdentifier(AccessibilityID.Settings.debugWeatherTime)

            DebugPickerRow(
                icon: "cloud",
                title: "Weather",
                selection: Binding(
                    get: { store.debugWeather.condition },
                    set: { store.send(.debugWeatherConditionSelected($0)) }
                ),
                options: SkyCondition.allCases,
                name: { Text(verbatim: $0.debugName) }
            )
            .debugRowEnabled(store.debugWeatherEnabled)
            .accessibilityIdentifier(AccessibilityID.Settings.debugWeatherCondition)

            Text(verbatim: "Development builds only. Weather choices are saved on this device. Return to an active tank to see changes.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }

    /// A tank that can still take steps. A finished one has nothing left to walk toward, so only
    /// the reset row acts on it.
    private var isRunning: Bool {
        tank.map { !$0.isCompleted } ?? false
    }
}

private struct DebugPickerRow<Value: Hashable>: View {
    let icon: String
    let title: String
    let selection: Binding<Value>
    let options: [Value]
    let name: (Value) -> Text

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            Picker(selection: selection) {
                ForEach(options, id: \.self) { option in
                    name(option).tag(option)
                }
            } label: {
                Text(verbatim: title)
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private extension TankForecast.Daylight {
    var debugName: String {
        switch self {
        case .day: "Day"
        case .dusk: "Dusk"
        case .night: "Night"
        }
    }
}

private extension SkyCondition {
    var debugName: String {
        switch self {
        case .clear: "Clear"
        case .partlyCloudy: "Partly cloudy"
        case .cloudy: "Cloudy"
        case .rain: "Rain"
        case .snow: "Snow"
        case .thunderstorm: "Thunderstorm"
        case .fog: "Fog"
        }
    }
}

private extension View {

    /// Dims a row with nothing to act on as well as disabling it: a plain-style button keeps its
    /// full colour when disabled, so the row would otherwise look tappable and do nothing.
    func debugRowEnabled(_ enabled: Bool) -> some View {
        disabled(!enabled)
            .opacity(enabled ? 1 : 0.4)
    }
}
#endif
