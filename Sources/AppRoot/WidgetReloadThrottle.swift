import Foundation
import Models
import Progression

/// Decides which of the app's snapshot distributions ask WidgetKit to reload the
/// home-screen widget.
///
/// WidgetKit gives a widget a daily budget of reloads, and a reload the app asks for from
/// the background is taken out of it. HealthKit wakes the app in the background with every
/// batch of steps, and each batch distributed twice (the step count, then the walk read
/// from it), so a day of walking spent the budget on step counts. With nothing left, the
/// widget's own reloads, which fetch its weather, were the ones WidgetKit turned down.
///
/// So in the background a distribution reloads only when the widget would look different
/// beyond its numbers (another tank, name, colour morph or stage, a new day, the walk's goal
/// met, the tank completed) or when the last background reload is `backgroundInterval` old.
/// In the foreground every distribution reloads: those are not counted against the budget.
/// The snapshot file is written every time either way, so the next reload draws the latest.
struct WidgetReloadThrottle: Equatable, Sendable {

    /// What the widget draws besides its numbers.
    struct Look: Equatable, Sendable {
        var tank: Tank?
        var stageID: String?
        var dayNumber: Int
        var walkMet: Bool?

        init(_ snapshot: WatchTankSnapshot) {
            tank = snapshot.tank
            stageID = snapshot.creature?.stage.id
            dayNumber = snapshot.dayNumber
            walkMet = snapshot.dailyWalk?.isMet
        }
    }

    /// The least time between two background reloads for numbers alone. Half an hour keeps
    /// a day of hourly step deliveries to about one reload each, inside WidgetKit's budget
    /// with room for the widget's own.
    static let backgroundInterval: TimeInterval = 30 * 60

    private(set) var lastLook: Look?
    private(set) var lastBackgroundReload: Date?

    /// Whether a distribution of `snapshot` at `now` should reload the widget, recording it
    /// when it does.
    mutating func shouldReload(_ snapshot: WatchTankSnapshot, isBackground: Bool, now: Date) -> Bool {
        let look = Look(snapshot)
        guard isBackground else {
            lastLook = look
            return true
        }
        let intervalPassed = lastBackgroundReload.map {
            now < $0 || now.timeIntervalSince($0) >= Self.backgroundInterval
        } ?? true
        guard look != lastLook || intervalPassed else { return false }
        lastLook = look
        lastBackgroundReload = now
        return true
    }
}
