#if os(iOS)
import CoreGraphics
import Models
import SpriteKit
import Testing

@testable import SharedUI

/// Guards on the emitter factory.
///
/// Particles are excluded from snapshots (the `pixfinTankParticlesEnabled`
/// seam), so nothing else in the suite looks at them at all — a kind can be
/// mistuned, mis-textured, or silently identical to another and no test
/// notices. These pin the properties that carry *meaning* rather than taste:
/// direction, blend, and whether a kind holds its depth.
@MainActor
struct ParticleEmitterFactoryTests {

    /// **Never compare an emitter property to an irrational constant exactly.**
    /// `SKEmitterNode` stores these as 32-bit floats, so a value assigned as
    /// `Double.pi` (3.141592653589793) reads back as 3.1415927410125732 — off by
    /// ~9e-8, which is enough for `==` to fail. Whole and half values (0, ±3,
    /// 0.5) survive the round trip exactly; almost nothing else does.
    private func isClose(_ value: CGFloat, _ expected: CGFloat, tolerance: CGFloat = 1e-5) -> Bool {
        abs(value - expected) < tolerance
    }

    /// Every declared kind must produce a configured emitter. The `switch` in
    /// `make(kind:)` is exhaustive so a new case can't be forgotten, but it
    /// could still be wired to a no-op branch.
    @Test("every ParticleKind produces an emitter with a texture and a lifetime")
    func everyKindIsConfigured() {
        for kind in ParticleKind.allCases {
            let emitter = ParticleEmitterFactory.make(kind: kind)
            #expect(emitter.particleTexture != nil, "\(kind) has no texture")
            #expect(emitter.particleLifetime > 0, "\(kind) has zero lifetime")
            #expect(emitter.particleScale > 0, "\(kind) has zero scale")
        }
    }

    /// Baitfish beat their tails, lily petals rock, and shrimp paddle.
    @Test("only baitfish, lily petals and shrimp use per-particle actions")
    func onlyExpectedKindsHaveParticleActions() {
        let animating: Set<ParticleKind> = [.baitfish, .lilypetal, .shrimp]
        for kind in ParticleKind.allCases {
            let hasAction = ParticleEmitterFactory.make(kind: kind).particleAction != nil
            #expect(hasAction == animating.contains(kind), "\(kind) has an unexpected animation configuration")
        }
    }

    // MARK: - Baitfish

    /// **Heading is baked into the texture**, because `SKEmitterNode` never
    /// orients a particle to its velocity. The silhouette faces left, so both
    /// the emission angle and the kind's own drift must also be leftward — and
    /// the driver's steps-parallax current is negative, so it reinforces rather
    /// than reverses them. Flip any one of the three and the school swims
    /// backwards.
    @Test("baitfish swim leftward, matching the texture's facing and the parallax current")
    func baitfishFaceTheirDirectionOfTravel() {
        let emitter = ParticleEmitterFactory.make(kind: .baitfish)
        #expect(isClose(emitter.emissionAngle, .pi), "emission should be leftward")
        #expect(emitter.xAcceleration < 0, "their own drift should be leftward too")
        #expect(emitter.emissionAngleRange < .pi / 6, "a school holds a heading")
    }

    /// Fish hold their depth. Any vertical acceleration makes the school read as
    /// sinking litter rather than as swimming animals, which is the single
    /// easiest way to ruin this kind.
    @Test("baitfish neither rise nor sink")
    func baitfishHoldDepth() {
        #expect(ParticleEmitterFactory.make(kind: .baitfish).yAcceleration == 0)
    }

    /// The school sits behind the tank's own creature, and **alpha is what puts
    /// it there now**. It used to be size as well — the scale was 0.26, about
    /// 8pt, against a creature that renders at 64–80pt — but the school was
    /// deliberately enlarged, so the size half of that argument is gone and this
    /// guards what is left.
    ///
    /// The remaining bound is a runaway check rather than a design statement: a
    /// fish larger than the creature it swims behind is a bug in anyone's
    /// reading. If the school ever stops reading as distant, alpha is the lever,
    /// because it is now the only one still doing that job.
    @Test("baitfish stay faint enough to read as distance")
    func baitfishRecede() {
        let emitter = ParticleEmitterFactory.make(kind: .baitfish)
        #expect(emitter.particleAlpha <= 0.6, "too opaque to read as distant")
        #expect(emitter.particleBlendMode == .alpha, "fish are opaque, not glows")
        #expect(emitter.particleScale <= 1.0, "a fish bigger than its canvas is upscaled mush")
    }

    // MARK: - Direction invariants across the catalog

    /// The kinds that carry their own sideways drift. This is the list the
    /// driver has to *compose* the parallax current onto rather than overwrite —
    /// it assigned outright for a long time, which silently zeroed all of them
    /// on day one. If a kind is added here, check `TankParticleDriver`.
    @Test("kinds with intrinsic horizontal drift actually declare it")
    func intrinsicDriftIsDeclared() {
        for kind in [ParticleKind.petals, .leaves, .snow, .baitfish, .seedfall, .lilypetal, .duckweed] {
            #expect(
                ParticleEmitterFactory.make(kind: kind).xAcceleration != 0,
                "\(kind) should declare its own horizontal drift"
            )
        }
    }

    /// `.whitewater` falls and `.fireflies` rise — the two kinds whose vertical
    /// direction is load-bearing rather than decorative. Whitewater falling is
    /// what makes dragon-gate's carp read as climbing against it; fireflies
    /// rising is the only upward layer in the app.
    @Test("whitewater falls and fireflies rise")
    func verticalDirectionsThatCarryMeaning() {
        #expect(ParticleEmitterFactory.make(kind: .whitewater).yAcceleration < 0)
        #expect(ParticleEmitterFactory.make(kind: .fireflies).yAcceleration > 0)
    }

    /// `.snow` is not a retint of `.marineSnow`: it is wind-driven weather, so
    /// it spreads wider and is carried sideways, where marine snow is a
    /// near-vertical column of detritus sinking through still deep water.
    @Test("snow is wind-driven where marine snow is a still column")
    func snowIsNotMarineSnow() {
        let snow = ParticleEmitterFactory.make(kind: .snow)
        let marine = ParticleEmitterFactory.make(kind: .marineSnow)
        #expect(snow.emissionAngleRange > marine.emissionAngleRange, "snow spreads wider")
        #expect(snow.xAcceleration != 0, "snow is blown sideways")
        #expect(marine.xAcceleration == 0, "marine snow sinks straight")
    }

    // MARK: - Shaped kinds must not fall back to the shared dot

    /// The theme's whole complaint was "everything is a dot". Each of these
    /// kinds exists because a disc could not carry what the scene needed, so a
    /// kind quietly reverting to the default circle texture is the specific
    /// regression worth catching — and it is invisible, because the emitter
    /// still works perfectly with the wrong sprite.
    @Test("every shaped kind overrides the default dot texture")
    func shapedKindsCarryTheirOwnTexture() {
        let dot = ParticleEmitterFactory.make(kind: .bubbles).particleTexture
        let shaped: [ParticleKind] = [
            .petals, .leaves, .snow, .whitewater, .baitfish,
            .seedfall, .rainstrike, .eyeshine, .lilypetal, .duckweed, .salpChain,
            .combJelly, .marineSnow, .driftingCreatures,
        ]
        for kind in shaped {
            let texture = ParticleEmitterFactory.make(kind: kind).particleTexture
            #expect(texture !== dot, "\(kind) fell back to the shared dot")
        }
    }

    /// Every Amazon kind draws its **own** texture rather than falling back to
    /// one of the two shared ones, which would be invisible in a diff and would
    /// leave the emitter working perfectly with the wrong sprite.
    @Test("no Amazon kind falls back to either shared texture")
    func amazonKindsOwnTheirTextures() {
        let dot = ParticleEmitterFactory.make(kind: .bubbles).particleTexture
        let glow = ParticleEmitterFactory.make(kind: .fireflies).particleTexture
        for kind in [ParticleKind.seedfall, .shrimp, .eyeshine, .lilypetal] {
            let texture = ParticleEmitterFactory.make(kind: kind).particleTexture
            #expect(texture !== dot, "\(kind) fell back to the shared dot")
            #expect(texture !== glow, "\(kind) fell back to the shared glow")
        }
    }

    // MARK: - Marine snow

    /// It is the catalog's only *irregular* silhouette, and irregular has to mean
    /// coarse. Fine noise is exactly what downsampling removes, so a
    /// high-frequency outline would arrive on screen as the circle this shape
    /// exists to escape — the harmonics are checked here rather than the drawn
    /// result, because frequency is the property that decides it.
    @Test("the floc outline is coarsely irregular, not noisy")
    func flocIsCoarselyIrregular() {
        let harmonics = ShapeMetrics.flocHarmonics
        #expect(!harmonics.isEmpty)
        #expect(harmonics.allSatisfy { $0.frequency <= 6 }, "high frequencies downsample away")
        let deviation = harmonics.reduce(0) { $0 + $1.amplitude }
        #expect(deviation > 0.3, "too round to read as debris: \(deviation)")
    }

    /// One texture serves every particle, so an irregular shape without a random
    /// starting rotation shows the same lumps facing the same way on every floc —
    /// a printed motif rather than debris. This is the requirement that comes
    /// with using a single asset for something meant to look varied.
    @Test("flocs start at random rotations so one texture reads as many")
    func flocsRotateRandomly() {
        let snow = ParticleEmitterFactory.make(kind: .marineSnow)
        #expect(snow.particleRotationRange >= 2 * .pi - 0.001, "identical lumps, identically aimed")
    }

    /// The near-vertical column is what separates this from Satoyama's `.snow`,
    /// which is wind-driven. Reshaping the particle must not quietly turn one
    /// into the other — a shared emitter profile is precisely the failure the
    /// per-journey particle rule exists to prevent.
    @Test("marine snow still falls as a column where snow blows sideways")
    func marineSnowStaysAColumn() {
        let marine = ParticleEmitterFactory.make(kind: .marineSnow)
        let weather = ParticleEmitterFactory.make(kind: .snow)
        #expect(marine.xAcceleration == 0, "detritus in still deep water has no wind")
        #expect(weather.xAcceleration != 0, "precondition: weather snow is wind-driven")
        #expect(marine.emissionAngleRange < weather.emissionAngleRange, "the column got wider")
    }

    // MARK: - Comb jelly

    /// **The journey's mechanic, not decoration.** `deep-sea-descent` depicts
    /// sinking, and nothing on screen moves the creature — what sells the descent
    /// is a layer travelling upward past it. Flip this sign and the scene stops
    /// depicting the one thing it is named for.
    ///
    /// Checked against `.marineSnow`, the sibling it shares a picker with, which
    /// falls: the two Deep Sea journeys read as opposite directions of travel and
    /// that is most of what separates them.
    @Test("comb jellies rise where marine snow falls")
    func combJelliesRise() {
        let jelly = ParticleEmitterFactory.make(kind: .combJelly)
        let snow = ParticleEmitterFactory.make(kind: .marineSnow)
        #expect(jelly.yAcceleration > 0, "the descent cue depends on this rising")
        #expect(snow.yAcceleration < 0, "precondition: its sibling sinks")
    }

    /// Gelatinous and near-transparent, like the salp chain and for the same
    /// reason — both are animals whose structure has to show through a body that
    /// barely does. Neither is a glow: `.bioluminescence` owns that in this theme,
    /// and an additive comb jelly would be indistinguishable from it.
    @Test("comb jellies are transparent bodies rather than glows")
    func combJelliesAreGelatinous() {
        let jelly = ParticleEmitterFactory.make(kind: .combJelly)
        // The bound is loose because most of the transparency now lives in the
        // mask rather than here: the body is drawn at a fraction of the rows'
        // opacity, and this multiplies both.
        #expect(jelly.particleAlpha <= 0.8, "a solid ctenophore is a blob")
        #expect(jelly.particleBlendMode == .alpha, "not a glow — biolum owns that here")
    }

    // MARK: - Salp chain

    /// Salps are gelatinous and transparent — you see the water through them,
    /// which is most of what separates a drifting chain from a solid object. The
    /// pairing with `.baitfish` is the point: both are animals drifting across a
    /// reef, and alpha is what says one is glass and the other is fish.
    @Test("salps are transparent rather than solid")
    func salpsAreGelatinous() {
        let salps = ParticleEmitterFactory.make(kind: .salpChain)
        #expect(salps.particleAlpha <= 0.6, "gelatinous means you see through it")
        #expect(salps.particleBlendMode == .alpha, "lit by the sun, not glowing on its own")
    }

    /// **The counterpart to duckweed's bounded rotation.** These are the two
    /// merged-clump silhouettes in the catalog and they take opposite calls: a
    /// duckweed frond hangs roots beneath it and must stay broadly upright, while
    /// a salp chain has no correct way up and tumbles freely as it drifts.
    ///
    /// Asserting them together is deliberate — the failure worth catching is
    /// someone copying one kind's rotation block into the other.
    @Test("a salp chain tumbles freely where duckweed may not")
    func salpsTumbleFreelyUnlikeDuckweed() {
        let salps = ParticleEmitterFactory.make(kind: .salpChain)
        let weed = ParticleEmitterFactory.make(kind: .duckweed)
        #expect(salps.particleRotationRange >= 2 * .pi - 0.001, "a chain has no way up")
        #expect(weed.particleRotationRange < salps.particleRotationRange,
                "duckweed's roots have to keep hanging downward")
    }

    // MARK: - Duckweed

    /// **The only kind in the catalog that does not move vertically at all.**
    /// Every other drifting layer sinks a little or rises; duckweed is defined
    /// by floating, and a mat that settles downward is just a leaf. This is also
    /// what separates it from `.petals`, the other clumped, sideways-rafting
    /// kind, which carries a slight sink.
    @Test("duckweed floats rather than sinking")
    func duckweedFloats() {
        let weed = ParticleEmitterFactory.make(kind: .duckweed)
        let petals = ParticleEmitterFactory.make(kind: .petals)
        #expect(weed.yAcceleration == 0, "duckweed floats; it must not sink")
        #expect(petals.yAcceleration < 0, "precondition: the raft it resembles does sink")
    }

    /// Rotation is **bounded**, unlike every other drifting kind. Petals and
    /// leaves tumble freely because neither has a correct way up, but a duckweed
    /// frond trails a root beneath it — so a free spin would hang those roots
    /// upward for half of every turn.
    ///
    /// The bound is the initial tilt plus whatever the slow turn accumulates
    /// across the longest lifetime. Keeping that inside a quarter turn is what
    /// makes a root still read as hanging.
    @Test("duckweed tilts but never turns far enough to invert its roots")
    func duckweedRotationStaysBounded() {
        let weed = ParticleEmitterFactory.make(kind: .duckweed)
        let longestLife = weed.particleLifetime + weed.particleLifetimeRange / 2
        let worstCase = weed.particleRotationRange / 2 + abs(weed.particleRotationSpeed) * longestLife
        #expect(weed.particleRotationRange > 0, "a mat of identical tilts reads as printed")
        #expect(worstCase < .pi / 2, "a root swung \(worstCase) rad no longer hangs")

        let petals = ParticleEmitterFactory.make(kind: .petals)
        #expect(petals.particleRotationRange > weed.particleRotationRange,
                "precondition: the freely-tumbling kinds really do tumble further")
    }

    /// It exists to stop `quiet-pond` drawing the shared dot, so what matters is
    /// that it carries its own silhouette. That check is durable: it holds however
    /// either kind is scaled.
    ///
    /// The size comparison under it is deliberately softer than the one it
    /// replaced, which asserted duckweed rendered several times larger than the
    /// dot. That held while the dot kinds sat at scale 0.3 and stopped holding
    /// when every kind moved to a single scale — the two now differ only because
    /// the dot is drawn on a 12pt canvas against everything else's 32pt. Keep it
    /// as a tripwire on that canvas gap closing, not as a statement about design.
    ///
    /// Compares against `.bubbles` because it is the shared dot that survived:
    /// `.pollen`, the kind duckweed actually displaced, went when `sunset-reef`
    /// stopped being the last thing using it.
    @Test("duckweed carries its own silhouette rather than the shared dot")
    func duckweedIsNotTheSharedDot() {
        let weed = ParticleEmitterFactory.make(kind: .duckweed)
        let dot = ParticleEmitterFactory.make(kind: .bubbles)
        #expect(weed.particleTexture !== dot.particleTexture, "duckweed fell back to the dot")
        func rendered(_ e: SKEmitterNode) -> CGFloat {
            (e.particleTexture?.size().width ?? 0) * e.particleScale
        }
        #expect(rendered(weed) > rendered(dot), "\(rendered(weed))pt vs \(rendered(dot))pt")
    }

    // MARK: - Amazon kinds

    /// **`.rainstrike` is a shed bubble, not the raindrop.**
    ///
    /// The kind was a single composite silhouette five times — bulb-over-tail
    /// with beads (four cuts, all exclamation marks), then a splash coronet, then
    /// a bulb with a bubble column. Every one of them forced the drop and its
    /// wake to share one motion, so the column slid down with the drop and read
    /// as an object being carried rather than a track being left. A sprite
    /// translates as a unit; no amount of redrawing escapes that.
    ///
    /// So the two were split. This emitter is the **wake**: one emitter rides
    /// each falling drop with `targetNode` set to the scene, so the bubbles are
    /// handed to scene space at birth and stay where they were shed. The drop
    /// itself is a plain sprite using `raindropBulbTexture`.
    ///
    /// Which makes the motion here a bubble's, not a drop's — near-stationary,
    /// creeping upward. **A real downward speed would be the old bug back**: the
    /// bubbles would stream away from the column instead of marking the path.
    @Test("rainstrike is a near-stationary rising bubble, not a falling drop")
    func rainstrikeIsAShedBubble() {
        let bubble = ParticleEmitterFactory.make(kind: .rainstrike)
        #expect(bubble.particleSpeed < 10, "a shed bubble marks a path; it does not travel")
        #expect(bubble.yAcceleration > 0, "and it is buoyant")
        #expect(isClose(bubble.emissionAngle, .pi / 2), "rising, not falling")
        #expect(bubble.xAcceleration == 0, "nothing pushes it sideways")

        // No spin: a round bubble gains nothing from it and it costs per-particle
        // work on the one layer that already allocates a node per drop.
        #expect(bubble.particleRotationSpeed == 0)
        #expect(bubble.particleRotationRange == 0)

        // The fade is what makes the column read as a *history* — the oldest
        // bubbles, furthest from the drop, are the faintest.
        #expect(bubble.particleAlphaSequence != nil, "the column needs to age")
    }

    /// The drop is a sprite rather than a particle, so nothing else in the suite
    /// touches it — and its shape lives entirely in pixels, so nothing would
    /// notice it reverting.
    ///
    /// It was a plain circle once, on the reasoning that a drop suspended in
    /// water genuinely is a sphere. True, and unreadable: at 10pt a circle is a
    /// dot. **This asserts the two things that make it a teardrop instead** — it
    /// is taller than it is wide, and its widest row sits *below* centre, which
    /// is the asymmetry a circle cannot have and the tip-up orientation the wake
    /// above it depends on.
    @Test("the raindrop is a teardrop, point up, not a circle")
    func raindropIsATeardrop() throws {
        let texture = ParticleEmitterFactory.raindropBulbTexture
        #expect(abs(texture.size().width - texture.size().height) < 0.001,
                "it draws on the shared square canvas")

        let image = texture.cgImage()
        let w = image.width, h = image.height
        try #require(w > 0 && h > 0)
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let widths: [Int] = pixels.withUnsafeMutableBytes { buffer -> [Int] in
            guard let base = buffer.baseAddress,
                  let context = CGContext(
                      data: base, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return [] }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            let raw = buffer.bindMemory(to: UInt8.self)
            return (0..<h).map { y in
                (0..<w).reduce(0) { $0 + (raw[(y * w + $1) * 4 + 3] > 128 ? 1 : 0) }
            }
        }
        try #require(!widths.isEmpty, "could not read the texture back")

        let rows = widths.enumerated().filter { $0.element > 0 }
        let top = try #require(rows.first?.offset)
        let bottom = try #require(rows.last?.offset)
        let widest = try #require(widths.enumerated().max(by: { $0.element < $1.element })?.offset)

        let height = bottom - top, maxWidth = widths.max() ?? 0
        #expect(height > maxWidth, "a teardrop is taller than it is wide: \(height) vs \(maxWidth)")
        // A circle's widest row is dead centre; the bulb puts this well below it.
        let centre = top + height / 2
        #expect(widest > centre,
                "the bulb must sit below centre — widest row \(widest) vs centre \(centre)")
    }

    /// Golden Shallows is pale straw in Light mode and deep amber in Dark mode,
    /// so a shrimp drawn in one tone vanishes into one of them: the first cut,
    /// ivory for green water, disappeared into the sand. **It has to carry
    /// both dark and light opaque ink** - a dark halo under a pale shell - and
    /// this reads the texture back to check it does, since the shape lives
    /// entirely in pixels and particles are absent from every snapshot.
    @Test("the shrimp carry dark and light ink, so they read on sand and on amber")
    func shrimpReadOnPaleAndDarkWater() throws {
        let texture = try #require(ShrimpParticleTextures.frames.first)
        let image = texture.cgImage()
        let w = image.width, h = image.height
        try #require(w > 0 && h > 0)
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let counts: (dark: Int, light: Int) = pixels.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress,
                  let context = CGContext(
                      data: base, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return (0, 0) }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            let raw = buffer.bindMemory(to: UInt8.self)
            var dark = 0, light = 0
            for i in 0..<(w * h) {
                let a = Double(raw[i * 4 + 3])
                guard a > 140 else { continue }
                // Un-premultiply, then Rec. 709 luma.
                let luma = (0.2126 * Double(raw[i * 4]) + 0.7152 * Double(raw[i * 4 + 1])
                    + 0.0722 * Double(raw[i * 4 + 2])) / a
                if luma < 0.35 { dark += 1 }
                if luma > 0.85 { light += 1 }
            }
            return (dark, light)
        }
        // A few stray antialiased edge pixels would clear zero; a real halo and
        // a real shell each cover more than 2% of the canvas.
        let floor = w * h / 50
        #expect(counts.dark > floor, "no dark halo to read on the pale sand: \(counts.dark)")
        #expect(counts.light > floor, "no pale shell to read on the amber: \(counts.light)")
    }

    /// Autorotation is the one thing everybody knows about a winged seed, and it
    /// comes from two halves that only work together: a spin faster than any
    /// other falling kind, and a texture whose mass sits off the canvas centre
    /// so that spin comes out as an orbit. This guards the half that is a
    /// number; the offset is guarded by the comment on
    /// `ShapeMetrics.samaraSeedOffset`.
    ///
    /// Note it is **not** the fastest in the catalog outright — `.whitewater`
    /// spins faster still, but that is a whirlpool churning rather than
    /// something falling, so the comparison that matters is against the other
    /// things dropping out of a canopy.
    @Test("seedfall spins faster than any other falling kind")
    func seedfallAutorotates() {
        let seed = ParticleEmitterFactory.make(kind: .seedfall)
        #expect(seed.yAcceleration < 0, "seeds fall")
        for kind in [ParticleKind.leaves, .petals, .snow, .marineSnow, .lilypetal] {
            #expect(
                ParticleEmitterFactory.make(kind: kind).particleRotationSpeed
                    < seed.particleRotationSpeed,
                "\(kind) spins at least as fast as the samara"
            )
        }
    }

    /// Eyes hold position the way the baitfish hold depth — and more so, since
    /// they hold it in both axes. Anything that drifts reads as a floating light
    /// rather than as an animal looking at you.
    @Test("eyeshine holds still and blinks rather than fading")
    func eyeshineHoldsPosition() {
        let eyes = ParticleEmitterFactory.make(kind: .eyeshine)
        #expect(eyes.yAcceleration == 0, "eyes do not sink")
        #expect(eyes.xAcceleration == 0, "or drift sideways")
        #expect(eyes.particleSpeed < 5, "a crawl at most")
        #expect(eyes.particleRotationSpeed == 0, "spinning eyes would be absurd")
        // The blink is a keyframe sequence, not a linear fade. Only the two
        // kinds that actually blink use one.
        #expect(eyes.particleAlphaSequence != nil, "the blink needs a sequence")
    }

    /// The lily petal rocks through `particleAction`. A constant spin on a
    /// 25 pt strap would make it plane like a thrown card.
    @Test("lilypetal rocks on an action instead of taking a constant spin")
    func lilyPetalRocksRatherThanTumbling() {
        let petal = ParticleEmitterFactory.make(kind: .lilypetal)
        #expect(petal.particleAction != nil, "the rock is an action")
        #expect(petal.particleRotationSpeed == 0, "and must not be doubled by a constant spin")
        #expect(petal.particleRotationRange > .pi, "though it still starts at any angle")
        // Contrast with Satoyama's petal, which rafts sideways where this sinks.
        #expect(petal.yAcceleration < 0, "lily petals sink")
        #expect(ParticleEmitterFactory.make(kind: .petals).particleRotationSpeed > 0)
    }

    // MARK: - Petal rafts

    /// 花筏 is a raft **on** the water, not 花吹雪, the blizzard falling through
    /// the air — a different word for a different phenomenon. The journey is
    /// named for the raft, so the particle has to drift rather than fall. The
    /// first cut dropped single petals and quietly depicted the wrong thing.
    @Test("petals raft sideways rather than falling")
    func petalsRaftRatherThanFall() {
        let petals = ParticleEmitterFactory.make(kind: .petals)
        #expect(isClose(petals.emissionAngle, .pi), "rafts drift sideways, with the current")
        #expect(petals.yAcceleration > -2, "a raft floats; it barely sinks")
        // Contrast: leaves are the falling kind and should stay that way.
        #expect(ParticleEmitterFactory.make(kind: .leaves).yAcceleration < -4)
    }

    // MARK: - Tomoe

    /// A tomoe reads at any rotation — unlike a streak, which has to point the
    /// way it travels — so it is free to spin, and the spin is what makes the
    /// layer read as churn rather than as rain. It still has to *fall*, which
    /// is what keeps dragon-gate's carp reading as climbing against it.
    @Test("whitewater swirls spin freely while still falling")
    func whitewaterChurns() {
        let water = ParticleEmitterFactory.make(kind: .whitewater)
        #expect(water.particleRotationSpeed > 0, "a swirl must spin or it is a blob")
        #expect(water.particleRotationRange > .pi, "and start at any angle")
        #expect(water.yAcceleration < 0, "but still fall past the climbing carp")
    }

    // MARK: - Electric spark

    /// The one emitter in the factory that belongs to a **creature** rather than
    /// to a journey — the electric eel's permanent crackle — so none of the
    /// `ParticleKind.allCases` sweeps above reach it. What they would have
    /// guaranteed is asserted here instead.
    @Test("the electric spark is configured and draws its own shape",
          arguments: [false, true])
    func electricSparkIsConfigured(reduceMotion: Bool) {
        let spark = ParticleEmitterFactory.makeElectricSpark(reduceMotion: reduceMotion)
        #expect(spark.particleTexture != nil, "no texture")
        #expect(spark.particleLifetime > 0, "zero lifetime")
        #expect(spark.particleScale > 0, "zero scale")
        #expect(spark.particleAlphaSequence != nil,
                "the sequence is where the brightness lives; without it the emitter is invisible")

        // Same regression the shaped kinds are guarded against, and just as
        // invisible: a spark reverting to the shared disc still emits perfectly.
        let dot = ParticleEmitterFactory.make(kind: .bubbles).particleTexture
        let glow = ParticleEmitterFactory.make(kind: .fireflies).particleTexture
        #expect(spark.particleTexture !== dot, "fell back to the shared dot")
        #expect(spark.particleTexture !== glow, "fell back to the shared glow")

        // A spark is over in a third of a second. Its alpha sequence carries the flash.
        #expect(spark.particleAction == nil, "a spark is too brief to animate")
    }

    /// A discharge has no correct way up and no relationship to gravity. One
    /// texture serves every particle, so without a full rotation range the whole
    /// field faces one way and reads as a printed motif rather than as
    /// electricity — the same trap the marine-snow floc records.
    @Test("sparks fire in every direction and neither rise nor sink",
          arguments: [false, true])
    func sparksAreOmnidirectional(reduceMotion: Bool) {
        let spark = ParticleEmitterFactory.makeElectricSpark(reduceMotion: reduceMotion)
        #expect(spark.yAcceleration == 0, "electricity neither floats nor sinks")
        #expect(spark.xAcceleration == 0, "and is not carried sideways")
        #expect(spark.particleBlendMode == .add, "an arc is light, not an object")
        #expect(isClose(spark.emissionAngleRange, .pi * 2), "arcs leave in every direction")
        #expect(isClose(spark.particleRotationRange, .pi * 2), "one texture, so it must spin")
    }

    /// **Reduce Motion keeps the cue and drops the flicker**, which is the whole
    /// shape of this accommodation and easy to get wrong in either direction.
    ///
    /// Suppressing the layer would erase how this species is recognised, and it
    /// is permanent rather than a one-shot flourish, so there would be nothing
    /// left to carry the trait. Leaving it alone would ship a flashing light.
    /// What actually changes is the *rate of change*: fewer sparks are born,
    /// each lasts longer and drifts slower — so about as many are on screen at
    /// any moment as before, and far fewer of them are appearing or vanishing.
    @Test("Reduce Motion calms the crackle without emptying the field")
    func reduceMotionCalmsTheSpark() {
        let lively = ParticleEmitterFactory.makeElectricSpark(reduceMotion: false)
        let calm = ParticleEmitterFactory.makeElectricSpark(reduceMotion: true)

        #expect(calm.particleBirthRate < lively.particleBirthRate, "fewer sparks are struck")
        #expect(calm.particleLifetime > lively.particleLifetime, "and each one lingers")
        #expect(calm.particleSpeed < lively.particleSpeed, "drifting instead of snapping away")

        // The cue survives: birth rate times lifetime is what is on screen at
        // any instant, and it is the number that must NOT collapse.
        let livelyOnScreen = lively.particleBirthRate * lively.particleLifetime
        let calmOnScreen = calm.particleBirthRate * calm.particleLifetime
        #expect(
            abs(calmOnScreen - livelyOnScreen) < livelyOnScreen * 0.25,
            "the field emptied out: \(calmOnScreen) sparks against \(livelyOnScreen)"
        )
    }
}
#endif
