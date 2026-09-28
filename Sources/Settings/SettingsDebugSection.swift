#if DEBUG
import AppDependencies
import ComposableArchitecture
import Models
import SharedUI
import Sharing
import SwiftUI

/// The last section of Settings in a development build, and absent from every other: three rows
/// that move a tank along without anybody walking.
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

    /// Read here rather than carried in `SettingsFeature.State`: they only decide which rows can
    /// act and show the count the add-steps row moves. Nothing on this screen changes them.
    @SharedReader(.currentTank) private var tank: Tank?
    @SharedReader(.currentLifetimeSteps) private var steps: Int

    init(store: StoreOf<SettingsFeature>) {
        self.store = store
    }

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

            Text(verbatim: "Development builds only. Steps arrive the way a Health update does, so the tank catches up when you go back to it.")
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

private extension View {

    /// Dims a row with nothing to act on as well as disabling it: a plain-style button keeps its
    /// full colour when disabled, so the row would otherwise look tappable and do nothing.
    func debugRowEnabled(_ enabled: Bool) -> some View {
        disabled(!enabled)
            .opacity(enabled ? 1 : 0.4)
    }
}
#endif
