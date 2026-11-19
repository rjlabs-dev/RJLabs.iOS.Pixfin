#include <metal_stdlib>
using namespace metal;

// Paints the diver's shell through a three-stop ramp, leaving its gunmetal parts as drawn.
//
// The sprites keep a gap in brightness between the gunmetal (no brighter than
// `gunmetalCeiling`) and the shell (no darker than `shellFloor`). A pixel brighter than the
// middle of the gap is shell: its brightness, from `shellFloor` to white, picks its colour from
// `dark` through `base` (at `baseStop` of the way) to `light`. A darker pixel is returned
// untouched. The two gap colours come in as colours rather than numbers, so they are measured in
// the same colour space as the pixel is.
//
// SwiftUI hands the pixel over premultiplied: its colour is divided by its alpha before it is
// measured and multiplied back after it is painted, so a soft edge keeps its alpha and is
// painted as the shell it belongs to, with no dark or light fringe.

static float diverLuminance(float3 color) {
    return dot(color, float3(0.299, 0.587, 0.114));
}

[[ stitchable ]] half4 diverShellRecolour(
    float2 position,
    half4 color,
    half4 gunmetalCeiling,
    half4 shellFloor,
    half4 dark,
    half4 base,
    half4 light,
    float baseStop
) {
    float alpha = float(color.a);
    if (alpha <= 0.0) {
        return color;
    }
    float3 straight = float3(color.rgb) / alpha;
    float brightness = diverLuminance(straight);
    float ceiling = diverLuminance(float3(gunmetalCeiling.rgb));
    float darkestShell = diverLuminance(float3(shellFloor.rgb));
    if (brightness <= (ceiling + darkestShell) * 0.5) {
        return color;
    }
    float along = saturate((brightness - darkestShell) / max(1.0 - darkestShell, 0.0001));
    float3 painted = along < baseStop
        ? mix(float3(dark.rgb), float3(base.rgb), along / baseStop)
        : mix(float3(base.rgb), float3(light.rgb), (along - baseStop) / max(1.0 - baseStop, 0.0001));
    return half4(half3(painted * alpha), color.a);
}
