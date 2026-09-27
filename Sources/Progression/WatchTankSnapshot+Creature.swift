import Models

extension WatchTankSnapshot {

    /// The species, growth stage and colour morph every glance surface renders
    /// for this snapshot, or `nil` when there is no active tank.
    ///
    /// Both ends of the watch link need this answer and must reach the same
    /// one: the phone to decide *which* sprite to transfer, the wrist to decide
    /// which sprite to look for in `CreatureSpriteCache`. Derived here, from the
    /// same `ProgressionBudgets` rules the bars use, rather than computed
    /// separately on each side - two copies of this arithmetic would drift on
    /// the first change to segment handling and the symptom would be a creature
    /// that silently stops appearing on the watch.
    /// The variant rides along inside the embedded `Tank` too, so a purchased
    /// morph reaches the wrist and the widget without the snapshot gaining a
    /// field - and both surfaces pick it up here rather than each reaching into
    /// the tank themselves, so neither can forget it.
    public var creature: (species: Species, stage: GrowthStage, variantID: String?)? {
        guard let tank else { return nil }
        let species = tank.companionSpecies
        return (species, species.growthStage(at: stageIndex), tank.variantID)
    }

    /// The stage index the creature is drawn at on every glance surface: the
    /// growth segment the tank's steps have reached, clamped to the species'
    /// ladder, exactly as the phone draws it (`Tank.displayedStageIndex`). The
    /// steps and the ladder both ride along on the snapshot, so the wrist and the
    /// widget need no extra field to agree with the screen. `0` with no tank.
    public var stageIndex: Int {
        guard let tank else { return 0 }
        let segment = ProgressionBudgets.stepsSegment(
            stepDelta: tankStepDelta,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.growthSegmentsPerBar
        )
        return tank.displayedStageIndex(forGrowthSegment: segment)
    }
}
