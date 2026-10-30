import Foundation

/// Per-keyframe particle layer configuration.
///
/// Lives on `Keyframe` because the schema lets a journey change its layer at a
/// segment boundary. **What no journey can change is how much of the layer
/// there is, or how fast it moves.** Every ambient layer is drawn at the
/// renderer's one standard density and one standard pace, at every point of
/// every journey (`TankParticleDriver.standardCoverage` / `standardSpeed`), so
/// a full tank's water looks exactly like a fresh tank's. Progress is carried
/// by the creature, the scenery and the hue, never by the particles.
///
/// **The per-keyframe `kind` switch is supported but currently unexercised.**
/// Every shipped journey holds one kind for its whole run, which makes this
/// field look like a per-journey setting that merely happens to be stored per
/// keyframe. `dragon-gate` did briefly use it — a still pond drifting
/// `.pollen` before switching to the falls — but that opening was cut, because
/// the keyframe is chosen from the *steps* fraction and the switch therefore
/// did not land until 12,000 of a tank's 40,000 steps: the quiet phase was
/// what every new user saw, and the flagship scene opened on a plain dot.
///
/// The capability itself is sound and cheap — renderers cache the emitter
/// against the last-seen kind and rebuild on change, so a switch costs one
/// allocation at the boundary. Just be aware nothing currently guards it, and
/// that a phase gated behind a later keyframe is a phase most users never
/// reach.
public struct ParticleConfig: Hashable, Codable, Sendable {

    public let kind: ParticleKind

    /// Trim on the renderer's standard pace. **1.0, the default and what every
    /// journey and every full-screen backdrop uses, is the standard itself.**
    ///
    /// It exists for one thing: a scene drawn *smaller* than the screen. The
    /// paywall carousel's cells are tanks seen at a third of the size, so they
    /// take a third of the pace, and the water crosses a cell the way it crosses
    /// a tank.
    ///
    /// **Never set it on a journey.** Journeys used to author a speed each, on
    /// top of a per-kind base, and later all shared a ramp that quickened as the
    /// tank filled. Both are gone: one pace, everywhere, all the way through.
    ///
    /// There was an `intensity` trim beside it, for a per-journey density. It
    /// went when density became one standard: its only user was
    /// `blackwater-night`'s 0.81, and that journey's first stage *is* the
    /// standard now.
    public let speed: Double

    /// How the layer occupies the scene. Every current journey uses `.ambient`.
    public let motion: ParticleMotion

    public init(
        kind: ParticleKind,
        speed: Double = 1.0,
        motion: ParticleMotion = .ambient
    ) {
        self.kind = kind
        // A trim on a renderer-owned pace, so it has no meaningful upper bound.
        // Only negatives are nonsense.
        self.speed = max(0, speed)
        self.motion = motion
    }
}

/// Where a particle layer lives in the scene.
///
/// The two cases are genuinely different animations rather than two settings of
/// one, which is why this is an enum and not a pair of optional knobs: a bounded
/// fall that spawned across the whole scene would be a band of particles hanging
/// in mid-water. Neither half is useful without the other, so they are not
/// separable.
public enum ParticleMotion: Hashable, Codable, Sendable {

    /// The shared ambient field: spawns edge-to-edge and is drawn at the
    /// renderer's standard density and pace, the same at every point of the
    /// journey. Every current journey uses this.
    case ambient

    /// A curtain entering at the top edge and falling `travelFraction` of the way
    /// down. Rain, and anything else that is weather rather than water.
    ///
    /// **The one layer not drawn at the standard.** The renderer gives the band
    /// its own pace and density (`TankParticleDriver.rainSpeed` /
    /// `rainCoverage`), because at the ambient standard a third of the screen
    /// takes about ten seconds to fall and the strip buys two or three drops:
    /// slow bubbles, not weather. Like every other layer it holds the same from
    /// the first step of the journey to the last.
    ///
    /// The travel distance is measured off the live scene, so it is a real
    /// invariant — it holds across phone and iPad, and across Reduce Motion,
    /// which slows the fall without shortening it.
    ///
    /// **This case is not rendered as an emitter field.** It is drawn by a pool
    /// of nodes, because the falling thing and the wake it leaves move
    /// differently and one particle can only have one motion. Which changes what
    /// `kind` means here: **it names the *wake*, not the thing that falls** — one
    /// emitter rides each faller and deposits its particles into the scene, so a
    /// kind used here has to be something that stays put once shed. A kind with
    /// real travel would stream away from the column instead of marking the path,
    /// which is precisely the bug the split was made to fix.
    case fallingBand(travelFraction: Double)
}

/// The visual species of a particle layer.
///
/// Most kinds were declared up front so future journeys could adopt them
/// without churn. Adding a *new* case is nonetheless safe: a `ParticleKind`
/// value is never serialized into any persisted store — tanks persist only
/// their journey `id` (`Tank.journeyID` / `GalleryRecord.journeyID`) and the
/// journey (and thus its keyframes' particle configs) is re-resolved from the
/// bundled catalog at render time. So an archived tank decodes fine even
/// after we ship a new kind; the enum's raw values only ever live in the
/// in-memory catalog. `.moonlight` was added post-v1 on exactly this basis.
///
/// Renderers fall back to a no-op when they don't know how to draw a
/// particular kind; that keeps the placeholder scene from crashing if a
/// journey somehow ends up referencing a kind the renderer hasn't tuned.
public enum ParticleKind: String, Hashable, Codable, Sendable, CaseIterable {

    /// Rising spherical bubbles. The v1-only kind, used by the three default
    /// journeys (freshwater drift, tropical reef swim, deep sea descent).
    case bubbles

    /// Reserved for deep-sea journeys: slow-falling marine snow (organic
    /// detritus drifting from above).
    case marineSnow

    /// Reserved for deep-sea / abyssal journeys: glowing motes of plankton
    /// or microbes, slow-pulsing.
    case bioluminescence

    /// Cool, silvery moonlight glints — pale motes catching the light on a
    /// reef after dark. Renders with the same soft additive glow as
    /// `.bioluminescence` but a silver-white (not cyan) tint, sparser and
    /// slower, so the moonlit reef reads distinctly from the abyssal
    /// bioluminescent drift. Used by the `moonlit-reef` journey.
    case moonlight

    /// A comb jelly rising through the twilight zone — an ovoid gelatinous body
    /// carrying longitudinal rows of beating cilia. Used by the `deep-sea-descent`
    /// journey.
    ///
    /// **The rows are the animal.** An ovoid on its own is a blob; the meridian
    /// comb rows running pole to pole are what name it, and they are why this
    /// reads at all against a near-transparent body.
    ///
    /// It rises, which is the journey's mechanic rather than decoration: nothing
    /// moves the creature during a descent, so a layer travelling upward past it
    /// is what sells the sinking. It replaced `.bubbles` there, which did the
    /// same job with the plain shared dot — `.bubbles` stays, since
    /// `freshwater-drift` still draws it.
    case combJelly

    /// A chain of linked salps drifting through warm dusk water — barrel-shaped
    /// gelatinous zooplankton, transparent, lit by a low sun rather than glowing
    /// on their own. Used by the `sunset-reef` journey.
    ///
    /// **The only linked form in the catalog.** Every other silhouette is a
    /// single object; this one reads as several joined, which is what keeps it
    /// clear of the reef's other two kinds — a `.baitfish` school by day and
    /// `.moonlight` glints at night.
    ///
    /// It took `sunset-reef` over from `.pollen`, which drew the plain shared
    /// dot and left the reef's premium dusk scene looking like the generic
    /// layer. Nothing else used `.pollen`, so that kind went with the change.
    case salpChain

    /// A small mat of duckweed drifting across still water — flat floating
    /// fronds, each trailing a single root, the signature of a pond calm enough
    /// for it to sit undisturbed. Used by the `quiet-pond` journey.
    ///
    /// It took that journey over from `.pollen`, which drew the shared dot at
    /// 3.6pt: joint-smallest in the catalog, and precisely the generic circle
    /// the shaped kinds exist to move away from. `.pollen` outlived that by one
    /// journey — `sunset-reef` kept it until `.salpChain` replaced it there too,
    /// and it was removed once nothing was left drawing it.
    case duckweed

    /// Yellow-green fireflies rising off a summer stream, blinking as they
    /// go. The **only kind that rises** — every other falls or hangs — and
    /// the only one whose alpha is driven by a keyframe sequence rather than
    /// a linear fade, so a mote can fade *in* and pulse instead of popping
    /// on at full brightness. Used by the `firefly-dusk` journey.
    case fireflies

    /// Sakura petals rafting down and tumbling as they fall — 花筏, the
    /// spring scene. Used by the `petal-raft` journey.
    case petals

    /// Momiji maple leaves falling — 紅葉, the autumn scene. The largest and
    /// fastest-tumbling of the falling kinds. Used by the `maple-fall`
    /// journey.
    case leaves

    /// A distant school of baitfish, drifting across the water column and
    /// flicking their tails as they go.
    ///
    /// The first kind whose particles **animate individually** rather than just
    /// translating: each fish runs a looping tail-beat, and because particles
    /// are born at staggered times the school desynchronises on its own. Reads
    /// as depth rather than as debris. The layer is deliberately **faint**, which
    /// is what sells the distance; it used to be deliberately small as well, and
    /// is no longer — at the size it now renders the school reads as nearer
    /// water, and only alpha holds it behind the tank's own creature.
    case baitfish

    /// Falling whitewater — aerated streaks tumbling down a cataract, the
    /// second half of the `dragon-gate` climb. The only kind drawn as an
    /// elongated streak rather than a dot or a leaf shape, and the only one
    /// with real gravity behind it: it falls fast and accelerates.
    ///
    /// It replaced `.bubbles` there for a reason beyond looking better. The
    /// carp is meant to be climbing *against* the current, and bubbles rise —
    /// so the old layer moved with the fish and quietly contradicted the
    /// journey it was illustrating. Water falling past it is the cue that
    /// makes the ascent read.
    case whitewater

    /// Wind-driven snowfall over a frozen pond — 雪見, the winter scene.
    /// Deliberately **not** `.marineSnow`: that kind is a near-vertical
    /// column with no lateral acceleration, which is right for detritus
    /// sinking through still deep water and wrong for weather. Used by the
    /// `snow-viewing` journey.
    case snow

    // MARK: Amazon kinds
    //
    // The current Amazon journeys use four distinct silhouettes: a winged
    // seed, a shrimp, paired eyes and a lily petal. The former storm's round
    // rain-wake bubble remains available to the legacy falling-band renderer.

    /// Winged seeds turning down through the flooded forest — the signature of
    /// `flooded-forest` (igapó).
    ///
    /// Not a fruit: a fruit is a blob, and winged seeds are what Amazon canopy
    /// trees actually shed. Frugivorous fish rising to eat them is the igapó's
    /// defining ecology, so the seed is the one object that says *flooded
    /// forest* rather than merely *green water*.
    ///
    /// Its texture carries the seed's mass **off the canvas centre**, because
    /// `SKEmitterNode` rotates a particle about the texture's centre — so an
    /// off-centre weight turns plain spin into an orbit, which is what
    /// autorotation looks like. Same class of trick as baking the heading into
    /// the baitfish silhouette.
    case seedfall

    /// The former River Storm journey's rain wake. Kept for falling-band
    /// rendering; no current journey uses weather as its identity.
    ///
    /// **The motion is the novel part, not the shape.** Every other kind
    /// travels one way for its whole life; this one is emitted downward fast
    /// against a *positive* `yAcceleration`, so it punches in, decelerates,
    /// stalls and drifts back up. Nothing else in the catalog reverses
    /// direction, and it happens to be exactly what a raindrop does to a water
    /// surface, which is why it reads without explanation.
    case rainstrike

    /// Translucent freshwater shrimp swimming right through Emerald Shallows.
    /// Ivory shell edges, darker eyes and animated swimmerets keep the small
    /// animals readable against both appearances of the jungle-green water.
    case shrimp

    /// Caiman eyeshine — pairs of amber lights holding still in the dark, the
    /// signature of `blackwater-night`.
    ///
    /// **The pairing is the recognition.** One light is anything; two at a
    /// fixed spacing is an animal looking at you. It is the only kind whose
    /// texture draws two separated objects as a single particle.
    ///
    /// **Its first stage is the app's particle standard.** Every layer is now
    /// drawn at the density and pace these pairs had on a fresh tank - a
    /// handful watching from the dark, which is unnerving, where a field of them
    /// is fairy lights.
    case eyeshine

    /// Petals shed by night-blooming giant water lilies — the signature of
    /// `night-lilies` (vitória-régia).
    ///
    /// Broad **obovate** blades, not the short notched ones of `.petals`: narrow
    /// where they attach, widest past the middle, blunt at the apex, and with
    /// **no notch** (the notch is the sakura signature, so its absence is the
    /// distinguisher rather than an omission).
    ///
    /// Drawn in **two colours at once** — *Victoria amazonica* opens white on its
    /// first night and is pink by its second, so a pond in flower carries both.
    ///
    /// The second kind to use `particleAction` after `.baitfish`. A broad flat
    /// blade planes rather than tumbling, so it rocks on a slow eased oscillation
    /// instead of taking the constant `particleRotationSpeed` every other falling
    /// kind uses.
    case lilypetal

    /// Marine life drifting past in silhouette — a fish, a jellyfish and an
    /// octopus — used by the **empty-tank** scene and nothing else.
    ///
    /// **The only kind drawn as three different shapes.** `.combJelly` and
    /// `.lilypetal` established that one kind can be several emitters; this is
    /// the first to vary the *texture* across them rather than the tint, which is
    /// what lets one particle layer hold three species.
    ///
    /// It exists because the empty tank is the one screen with no creature in it.
    /// Everything else there is an invitation — a hero, a line of copy, a
    /// pulsing button — and a field of anonymous bubbles said nothing about what
    /// the app is for. Shapes you can name do.
    ///
    /// They **drift laterally** rather than rising or falling, which is the other
    /// thing separating this from every other kind: these are animals crossing
    /// the frame, not matter obeying gravity.
    case driftingCreatures
}
