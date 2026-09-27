import AppDependencies
import Models

extension WatchTankSnapshot {

    /// The water every glance draws behind this snapshot: the home-screen widget
    /// and the watch app.
    ///
    /// The tank's journey, from the bundled catalog, at the keyframe the tank is
    /// drawing: the whole scenery segments its bar has crossed, over the journey's
    /// segment count (`Tank.stepsSegmentsPerBar`), which is what the tank's own
    /// backdrop reads when its bar is at rest. So the glances and the tank show
    /// the same palette, the same particles and the same density. A finished tank
    /// takes the journey's last keyframe, as its share card does, a journey the
    /// catalog no longer has falls back to the theme's default, as every render
    /// path does, and with no tank the water is Still Water.
    ///
    /// Here beside `creature` for the reason that is: both glances need the
    /// answer, and two copies of the arithmetic would drift on the first change
    /// to how the scenery is paced. Read from the catalog rather than carried on
    /// the snapshot, because the catalog is compiled data rather than state, so
    /// every mount of a glance draws the same water without having to be handed
    /// it.
    public var glanceWater: GlanceWater {
        guard let tank else { return .stillWater }
        let progress: Double
        if tank.isCompleted {
            progress = 1
        } else {
            let segment = ProgressionBudgets.stepsSegment(
                stepDelta: tankStepDelta,
                tankOrdinal: tank.tankOrdinal,
                segmentsPerBar: tank.stepsSegmentsPerBar
            )
            progress = Double(segment) / Double(max(1, tank.stepsSegmentsPerBar))
        }
        let theme = tank.companionSpecies.theme
        return .journey(
            BundledJourneyRepository().scene(journeyID: tank.journeyID, theme: theme, progress: progress),
            theme: theme
        )
    }
}
