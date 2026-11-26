# Launch artwork

`PixfinLaunchScreen.storyboard` draws Pixfin rising out of the water in the middle of the
screen: `PixfinLaunchArtwork.png` (300, 600 and 900 px wide for 1x, 2x and 3x), the helmet and
shoulders in the yellow suit with the face and lamps lit, cropped at 0.78 of the body sprite's
height and fading out from 0.60, on the named colour `LaunchBackground` (pale water `#DCEFF6`,
deep water `#0F3446` in dark). The picture is 0.62 of the screen's width, at most 300 pt,
centred, height 0.79338 of its width. Keep the PNGs in the iOS app target's Copy Bundle
Resources phase, referenced by file name.

The in-app launch screen, `PixfinLaunchView` in the Diver target, opens on the same picture
(`pixfin-launch-body`, the same PNGs) at the same place on the same colour
(`launch-background`), then cross-fades into the live diver, which bobs and waves, with bubbles rising behind it
(`LaunchBubbles`). The still has no bubbles, so they fade in with the cross-fade. Its layout
numbers are `LaunchArt` in `Sources/Diver/PixfinLaunchView.swift`; change them and the
storyboard's constraints together (`LaunchArtTests` pins the shared ones).

The picture is rendered from the app's own sprites, `diver-body` recoloured through the yellow
suit's ramp with the face and lamps drawn as `DiverView` draws them, the same way as the app
icon's layer (`AppIcon.icon`). Redo it from those sources, never by hand.
