// Pictures that are drawings (SVG). A sign in one color would be black on black, so it gets the ink of Bloodcast's own signs, and
// stands small in the middle of its place, in a row on the tile that they have too. A drawing in colors stays as it is and fills its place.
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#include "tile.inc"

// The side of such a sign, in points: alone, and on the tile in a row.
#define SIGN_SIDE 48.0
#define SIGN_IN_ROW 14.0

static bool is_drawing(const uint8_t *bytes, size_t len) {
    // What names other texts can make a small file endless.
    if (len < 5 || len > (1 << 20) || memmem(bytes, len, "<!ENTITY", 8)) return false;
    size_t at = 0;
    while (at < len && (bytes[at] <= ' ' || bytes[at] == 0xEF || bytes[at] == 0xBB || bytes[at] == 0xBF)) at++;
    return at < len && bytes[at] == '<' && memmem(bytes, len < 4096 ? len : 4096, "<svg", 4);
}

// Whether all that can be seen of these straight pixels is one shade of grey.
static bool is_sign(const uint8_t *rgba, size_t count) {
    int least = 256, most = -1;
    for (size_t i = 0; i < count; i++) {
        const uint8_t *p = rgba + i * 4;
        if (p[3] < 128) continue;
        for (int k = 0; k < 3; k++) {
            if (p[k] < least) least = p[k];
            if (p[k] > most) most = p[k];
        }
    }
    return most >= 0 && most - least <= 16;
}

static double sign_side(double w, double h) { return fmax(w, h) <= TILE_SIDE ? SIGN_IN_ROW : fmin(SIGN_SIDE, fmin(w, h)); }

static void in_ink(uint8_t *rgba, size_t count, uint32_t ink) {
    for (size_t i = 0; i < count; i++) for (int k = 0; k < 3; k++) if (rgba[i * 4 + 3]) rgba[i * 4 + k] = (uint8_t)(ink >> (16 - 8 * k));
}
