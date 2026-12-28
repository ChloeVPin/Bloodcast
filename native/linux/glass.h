// How each kind of glass looks.
#pragma once
#include <stdbool.h>

// `GlassRim.glow_spread` names one of these; `glass.blood` has the same list.
typedef enum { GLASS_REGULAR, GLASS_CLEAR, GLASS_LENS, GLASS_PANEL, GLASS_KINDS } GlassKind;

// The first four rows go to the shader as they are. Lengths in points, colours and amounts as seen (sRGB).
typedef struct {
    float blur, bevel, bend, saturation; // how soft; the edge that bends and how far, both as a share of the height
    float gain, lift, flat, rim;         // luminance * gain + lift; how much `face` covers of it; the lit line's width
    float face[4];                       // all there is when nothing can be seen through it
    float along, side, glow, glow_depth; // light on edges that face up or down, on the others, and inside the edge
    float cast_blur, cast_dy, cast, line; // its shadow, and the dark line along the sides
} Optics;

Optics bloodcast_optics(GlassKind kind, bool light, bool more_contrast);
