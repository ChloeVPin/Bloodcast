// Where the guide to a permission floats, for windows of every size and place, and which step it shows.
#include <stdio.h>
#include "../../native/mac/allow_place.h"

static int bad;
static void expect(bool ok, const char *what) { if (!ok) bad++, printf("FAIL %s\n", what); }

int main(void) {
    const AllowBox none = {0}, screens[] = {{0, 70, 1440, 797}, {0, 0, 1920, 1050}, {-1280, 200, 1280, 690}, {0, 60, 1147, 650}};
    const double wide[] = {600, 715, 740, 900, 1100}, high[] = {460, 598, 700, 1200};
    int seen = 0, centred = 0;
    for (int r = 0; r < 4; r++) for (int w = 0; w < 5; w++) for (int h = 0; h < 4; h++) for (int x = 0; x <= 10; x++) for (int y = 0; y <= 10; y++) {
        const AllowBox room = screens[r];
        const AllowBox s = {room.x - 200 + x * room.w / 10, room.y - 100 + y * room.h / 10, wide[w], high[h] < room.h ? high[h] : room.h};
        const AllowBox sheet = {s.x + s.w / 2 - 230, s.y + s.h - 400, 460, 310};
        for (int asks = 0; asks < 2; asks++) {
            const AllowBox b = allow_at(s, asks ? sheet : none, room);
            seen++;
            expect(b.x >= room.x && b.y >= room.y && b.x + b.w <= room.x + room.w && b.y + b.h <= room.y + room.h, "it is always on the screen");
            // It goes beside their window rather than over the +, where there is a side to go to.
            const bool side = s.x - room.x >= ALLOW_WIDE + 2 * ALLOW_EDGE || room.x + room.w - s.x - s.w >= ALLOW_WIDE + 2 * ALLOW_EDGE;
            if (side) expect(!allow_overlap(b, s) || b.y + b.h - s.y <= ALLOW_COVERS, "it leaves the list free");
            if (fabs(b.x + b.w / 2 - s.x - s.w / 2) < 0.01 && fabs(s.y - b.y - b.h - ALLOW_EDGE) < 0.01) centred++;
        }
    }
    expect(centred > seen / 6, "it is in the middle below the window where there is room");
    const AllowBox usual = allow_at((AllowBox){600, 400, 740, 598}, none, screens[1]);
    expect(usual.x == 770 && usual.y == 400 - ALLOW_EDGE - ALLOW_HIGH, "a window as macOS makes it");

    expect(allow_step(true, false, false, false, false) == STEP_PAGE, "the page");
    expect(allow_step(true, false, false, false, true) == STEP_MENU, "its menu");
    expect(allow_step(true, false, false, true, false) == STEP_SHEET, "the question how far");
    expect(allow_step(true, false, true, true, false) == STEP_PASSWORD, "the password above that");
    expect(allow_step(false, false, false, true, true) == STEP_PAGE, "a list with switches has no such steps");
    expect(allow_step(false, true, true, true, true) == STEP_DONE, "allowed");

    AllowSpring s = {0};
    double most = 0;
    for (int i = 0; i < 120; i++) allow_spring(&s, 1, 420, 30, 1.0 / 60), most = fmax(most, s.is);
    expect(allow_rests(&s, 1, 0.002) && most < 1.2, "it comes to rest");
    s = (AllowSpring){0};
    allow_spring(&s, 1, 420, 30, 5);
    expect(fabs(s.is) < 2, "a late picture throws it nowhere");
    if (!bad) printf("ok   the guide to a permission has a place beside %d windows\n", seen);
    return bad != 0;
}
