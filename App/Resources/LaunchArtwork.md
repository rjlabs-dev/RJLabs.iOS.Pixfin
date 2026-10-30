# Launch artwork

`PixfinLaunchScreen.storyboard` references `PixfinLaunchArtwork.png` directly.
Keep its 180 px, 360 px (`@2x`), and 540 px (`@3x`) PNGs in the iOS app target's
Copy Bundle Resources phase. This gives the native launch screen its own images
without relying on an asset-catalog lookup during launch.

The PNGs contain the right-facing fish and footprints on a transparent background.
The storyboard supplies the solid sRGB `#004151` background, matching
`Sources/SharedUI/PixfinLaunchView.swift`.

The in-app loading screen uses the equivalent `pixfin-launch-mark` image set in
SharedUI's resource bundle.
