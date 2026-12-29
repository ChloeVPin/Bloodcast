#include "liquid.h"
#include <math.h>

// How much of the bend goes when it is pushed hard, and the spring that brings it back in about two seconds. A Mac has the
// same ones.
#define GIVE 0.9f
#define STIFF 70.0f
#define DAMP 5.0f
#define STILL 0.007f // a point of the bend, which nobody sees

// Where the spring was let go and when, and the pushes that follow each other.
static struct { float from, held; uint64_t at, last; bool swings; } g;

static float swing_at(uint64_t now) {
    if (!g.swings) return 0;
    float t = (float)(now - g.at) / 1e9f, slows = DAMP / 2, turns = sqrtf(STIFF - slows * slows), left = expf(-slows * t);
    return fabsf(g.from) * left < STILL ? 0 : g.from * left * (cosf(turns * t) + slows / turns * sinf(turns * t));
}

void bloodcast_liquid_push(float by, uint64_t now) {
    if (fabsf(by) < 0.01f) return;
    // Many small pushes, as a scroll sends them, add up while they follow each other.
    float left = g.last ? g.held * expf((float)(now - g.last) / -2e8f) : 0;
    g.held = fminf(1, fmaxf(-1, left + by));
    g.last = now;
    float shown = swing_at(now);
    g.from = shown + (GIVE * g.held - shown) * 0.7f;
    g.at = now;
    g.swings = true;
}

bool bloodcast_liquid_step(uint64_t now, float *swing) {
    if (!g.swings) return false;
    *swing = swing_at(now);
    // Exactly 0 between two swings is not the end.
    if (fabsf(g.from) * expf(-DAMP / 2 * (float)(now - g.at) / 1e9f) < STILL) g.swings = false;
    return true;
}

bool bloodcast_liquid_swings(void) { return g.swings; }
void bloodcast_liquid_end(void) { g = (typeof(g)){}; }
