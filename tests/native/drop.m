// Checks native/mac/drop.inc with a grid of three tiles to a line, the last line with two.
#include <stdbool.h>
#include <stdio.h>
#include "../../native/mac/drop.inc"

static int g_failed;
static void check(bool ok, const char *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what);
    g_failed += !ok;
}

int main(void) {
    float t[5 * 4];
    for (int i = 0; i < 5; i++) {
        const float at[4] = {10 + (float)(i % 3) * 104, 100 + (float)(i / 3) * 110, 100, 106};
        for (int k = 0; k < 4; k++) t[i * 4 + k] = at[k];
    }
    check(drop_slot(t, 5, 4, 20, 150) == 0, "the left half of a tile is the place before it");
    check(drop_slot(t, 5, 4, 100, 150) == 2 && drop_slot(t, 5, 4, 130, 150) == 2, "its right half and what follows are the place before the next one");
    check(drop_slot(t, 5, 4, 310, 150) == 5 && drop_slot(t, 5, 4, 900, 150) == 5, "past the last one is the end of the line");
    check(drop_slot(t, 5, 4, 0, 250) == 6 && drop_slot(t, 5, 4, 300, 250) == 9, "the last line ends after its last tile, also where it is not full");
    check(drop_slot(t, 5, 4, 20, 208) == 0, "between two lines belongs to the upper one");
    check(drop_slot(t, 5, 4, 20, 50) == -1 && drop_slot(t, 5, 4, 20, 500) == -1 && drop_slot(t, 0, 4, 20, 150) == -1, "elsewhere there is no place");
    return g_failed > 0;
}
