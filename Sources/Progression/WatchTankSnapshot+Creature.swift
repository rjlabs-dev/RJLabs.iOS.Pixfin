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
        let segment = ProgressionBudgets.waterSegment(
            logCount: tankWaterLogCount,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.waterSegmentsPerBar
        )
        // Floored by the stage the tank has reached, exactly as the phone draws it. The floor
        // rides along inside the embedded `Tank`, so the wrist and the widget need no extra
        // field on the snapshot to agree with the screen the sprite was chosen for.
        let index = tank.displayedStageIndex(forWaterSegment: segment)
        return (species, species.growthStage(forWaterSegment: index), tank.variantID)
    }
}
