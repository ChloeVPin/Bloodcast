#include "glass.h"

// Measured on macOS 26. `bevel` and `bend` are those of a dome a quarter as wide as the glass is high.
static const Optics GLASS[2][GLASS_KINDS] = {
    { // dark
        [GLASS_REGULAR] = {9.0f, 0.25f, 0.5f, 0.55f, 0.22f, 0.160f, 0.0f, 1.0f, {0.170f, 0.165f, 0.170f, 1.0f}, 0.20f, 0.02f, 0.055f, 3.0f, 16.0f, 4.0f, 0.30f, 0.70f},
        [GLASS_CLEAR] = {3.0f, 0.25f, 0.5f, 0.50f, 0.50f, 0.016f, 0.0f, 1.0f, {0.170f, 0.165f, 0.170f, 1.0f}, 0.24f, 0.03f, 0.055f, 3.0f, 14.0f, 3.0f, 0.24f, 0.60f},
        [GLASS_LENS] = {0.0f, 0.30f, 0.5f, 1.05f, 1.0f, 0.02f, 0.0f, 0.8f, {0.900f, 0.900f, 0.900f, 1.0f}, 0.55f, 0.10f, 0.10f, 2.5f, 8.0f, 2.0f, 0.26f, 0.35f},
        [GLASS_PANEL] = {14.0f, 0.10f, 0.12f, 0.9f, 0.60f, 0.03f, 0.0f, 1.0f, {0.080f, 0.070f, 0.075f, 1.0f}, 0.05f, 0.012f, 0.008f, 3.0f, 30.0f, 10.0f, 0.42f, 0.45f},
    },
    { // light
        [GLASS_REGULAR] = {9.0f, 0.25f, 0.5f, 0.40f, 0.08f, 0.905f, 0.0f, 1.0f, {0.980f, 0.980f, 0.980f, 1.0f}, 0.80f, 0.30f, 0.15f, 3.0f, 16.0f, 4.0f, 0.12f, 0.08f},
        [GLASS_CLEAR] = {3.0f, 0.25f, 0.5f, 0.50f, 0.494f, 0.267f, 0.0f, 1.0f, {0.900f, 0.900f, 0.900f, 1.0f}, 0.60f, 0.20f, 0.10f, 3.0f, 14.0f, 3.0f, 0.12f, 0.08f},
        [GLASS_LENS] = {0.0f, 0.30f, 0.5f, 1.05f, 0.98f, 0.02f, 0.0f, 0.8f, {1.0f, 1.0f, 1.0f, 1.0f}, 0.85f, 0.35f, 0.15f, 2.5f, 8.0f, 2.0f, 0.14f, 0.06f},
        [GLASS_PANEL] = {14.0f, 0.10f, 0.12f, 0.9f, 0.35f, 0.62f, 0.0f, 1.0f, {0.960f, 0.960f, 0.965f, 1.0f}, 0.50f, 0.20f, 0.05f, 3.0f, 30.0f, 10.0f, 0.26f, 0.16f},
    },
};

Optics bloodcast_optics(GlassKind kind, bool light, bool more_contrast) {
    Optics o = GLASS[light][kind];
    if (more_contrast) {
        // Nothing shows through, and the edge is a line all around.
        o.flat = 1.0f;
        o.along = o.side = light ? 0.0f : 0.45f;
        o.glow = 0.0f;
        o.line = 0.6f;
    }
    return o;
}
