// Finds the place between the tiles of a grid that something is dropped at. It knows nothing of macOS, for tests/native/drop.m.
#include <stddef.h>
#include <stdint.h>

// `tiles` holds the x, y, width and height of each, line by line, and `gap` is what lies between two lines. Returns twice the
// number of the tile that it goes before, or that and 1 for the end of a line, after its last tile. -1 when (`x`, `y`) is at no
// line.
static int64_t drop_slot(const float *tiles, size_t count, float gap, float x, float y) {
    int64_t last = -1;
    for (size_t i = 0; i < count; i++) {
        const float *t = tiles + i * 4;
        if (y < t[1] || y >= t[1] + t[3] + gap) continue;
        if (x < t[0] + t[2] / 2) return (int64_t)i * 2;
        last = (int64_t)i * 2 + 1;
    }
    return last;
}
