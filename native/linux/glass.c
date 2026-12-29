#include "glass.h"

// How far a window bends what is behind it at most, and over how many points from the edge.
#define LIQUID_BEND 150.0f
#define LIQUID_WIDE 48.0f

// Black, white, the ceilings, the bevel and the bend follow what the system's own glass filter is set to, the lines and
// the glow what they measure on a Mac.
static const Optics GLASS[2][GLASS_KINDS] = {
    { // dark
        [GLASS_REGULAR] = {0.125f, 1.125f, 1.30f, 0.0f, 0.60f, 0.35f, 8.0f, 0.5f, 0.25f, 0.50f, 0.60f, 0.13f, 0.085f, 0.72f, 14.0f, 0.13f, {0.185f, 0.178f, 0.183f, 1.0f}},
        [GLASS_CLEAR] = {0.126f, 1.083f, 1.06f, 0.0f, 0.92f, 0.92f, 0.75f, 1.0f, 0.36f, 0.65f, 0.0f, 0.18f, 0.06f, 0.70f, 14.0f, 0.0f, {0.240f, 0.235f, 0.240f, 1.0f}},
        [GLASS_LENS] = {0.02f, 1.0f, 1.05f, 0.0f, 1.0f, 1.0f, 0.0f, 0.0f, 0.36f, 0.65f, 0.0f, 0.55f, 0.10f, 0.45f, 9.0f, 0.22f, {0.880f, 0.880f, 0.880f, 1.0f}},
        [GLASS_RIM] = {.bevel = 0.25f, .spill = -1.0f, .line = 0.13f, .glow = 0.085f, .cast_blur = 14.0f, .cast = 0.13f},
    },
    { // light
        [GLASS_REGULAR] = {0.40f, 1.03f, 1.20f, 0.20f, 0.950f, 0.958f, 8.0f, 0.5f, 0.25f, 0.50f, 0.60f, 0.90f, 0.20f, 0.29f, 22.0f, 0.12f, {0.975f, 0.975f, 0.980f, 1.0f}},
        [GLASS_CLEAR] = {0.126f, 1.083f, 1.06f, 0.0f, 0.92f, 0.92f, 0.75f, 1.0f, 0.36f, 0.65f, 0.0f, 0.70f, 0.12f, 0.22f, 14.0f, 0.06f, {0.930f, 0.930f, 0.935f, 1.0f}},
        [GLASS_LENS] = {0.0f, 1.0f, 1.05f, 0.0f, 1.0f, 1.0f, 0.0f, 0.0f, 0.36f, 0.65f, 0.0f, 0.90f, 0.15f, 0.18f, 9.0f, 0.12f, {1.0f, 1.0f, 1.0f, 1.0f}},
        [GLASS_RIM] = {.bevel = 0.25f, .spill = -1.0f, .line = 0.85f, .glow = 0.20f, .cast_blur = 16.0f, .cast = 0.10f},
    },
};

// What stands on the settings while another window has the keyboard: flat, with a thin dark line around, as measured on a Mac.
static const Optics RESTS[2] = {
    {0.10f, 1.15f, 1.30f, 0.0f, 0.60f, 0.35f, 8.0f, 0.5f, 0.25f, 0.50f, 0.60f, 0.0f, 0.0f, -0.65f, 14.0f, 0.0f, {0.185f, 0.178f, 0.183f, 1.0f}}, // dark
    {0.40f, 1.03f, 1.20f, 0.20f, 0.857f, 0.857f, 8.0f, 0.5f, 0.25f, 0.50f, 0.60f, 0.0f, 0.0f, -0.20f, 16.0f, 0.0f, {0.975f, 0.975f, 0.980f, 1.0f}}, // light
};

Optics bloodcast_glass_of(const BloodcastLook *l, GlassKind kind) {
    const bool on_settings = l->settings && kind == GLASS_REGULAR;
    Optics o = on_settings && l->rests ? RESTS[l->light] : GLASS[l->light][kind];
    if (l->more_contrast) {
        // Nothing shows through, and a line goes all around, dark on light: `spill` and `line` below 0 ask for that.
        o.spill = -1.0f;
        o.glow = o.side = 0.0f;
        o.line = l->light ? -0.55f : 0.6f;
    }
    if (on_settings && l->light && !l->more_contrast) o.side = 0.245f;
    else if (on_settings) o.cast = 0.0f;
    return o;
}

// The glass of a whole window, the same for the search and for Settings.
Optics bloodcast_pane_of(const BloodcastLook *l) {
    Optics o = bloodcast_glass_of(l, l->clear ? GLASS_CLEAR : GLASS_REGULAR);
    o.glow = l->light ? 3.0f : 1.65f;
    if (l->more_contrast) return o;
    o.line = l->light ? 0.17f : 0.10f;
    // It bends like water, as in native/mac/liquid.m.
    o.bevel = -LIQUID_WIDE;
    o.bend = LIQUID_BEND * (1.0f - l->swing);
    return o;
}
