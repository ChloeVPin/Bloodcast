// Where the guide to a permission floats over the window of System Settings, and which step it shows. Everything is counted
// from the bottom, as macOS counts windows.
#pragma once
#include <math.h>
#include <stdbool.h>

// What Bloodcast asks for, as in `Native.allow`.
enum { ALLOW_PASTE = 1, ALLOW_DISK, ALLOW_LOGIN, ALLOW_CLIPBOARD };

// The steps. Only the first and the last are there for every permission.
enum { STEP_PAGE, STEP_MENU, STEP_SHEET, STEP_PASSWORD, STEP_DONE, STEPS };

typedef struct { double x, y, w, h; } AllowBox;

#define ALLOW_WIDE 400.0
#define ALLOW_HIGH 182.0
#define ALLOW_EDGE 12.0
// So much of their window it may cover before it goes to its side. The + that has to be clicked is near the lower edge.
#define ALLOW_COVERS 64.0

static inline bool allow_overlap(AllowBox a, AllowBox b) { return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h; }
static inline double allow_within(double at, double from, double to) { return to < from ? from : fmin(to, fmax(from, at)); }

// In the middle below their window `s`, whatever size that has, and never off the screen `room`. Without room there it goes to
// the side with more of it, and as the last resort lies over the lower edge. A question that macOS lays over that window,
// `sheet`, stays free as well. Without one it is empty.
static inline AllowBox allow_at(AllowBox s, AllowBox sheet, AllowBox room) {
    const double low = room.y + ALLOW_EDGE, high = room.y + room.h - ALLOW_EDGE - ALLOW_HIGH;
    const double first = room.x + ALLOW_EDGE, last = room.x + room.w - ALLOW_EDGE - ALLOW_WIDE;
    const double end = sheet.w > 0 ? fmin(s.y, sheet.y) : s.y, below = end - ALLOW_EDGE - ALLOW_HIGH;
    const double before = s.x - ALLOW_EDGE - ALLOW_WIDE, after = s.x + s.w + ALLOW_EDGE;
    AllowBox b = {allow_within(s.x + (s.w - ALLOW_WIDE) / 2, first, last), allow_within(below, low, high), ALLOW_WIDE, ALLOW_HIGH};
    if (b.y - below <= (sheet.w > 0 ? 0 : ALLOW_COVERS) || (before < first && after > last)) return b;
    b.x = after <= last && (before < first || last - after >= before - first) ? after : before;
    b.y = allow_within(s.y + (s.h - ALLOW_HIGH) / 2, low, high);
    return b;
}

// What is seen of System Settings tells the step, for macOS lets nobody look into its windows without this permission.
static inline int allow_step(bool by_hand, bool allowed, bool password, bool sheet, bool menu) {
    if (allowed) return STEP_DONE;
    if (password) return STEP_PASSWORD;
    if (!by_hand) return STEP_PAGE;
    return sheet ? STEP_SHEET : menu ? STEP_MENU : STEP_PAGE;
}

typedef struct { double is, speed; } AllowSpring;
static inline void allow_spring(AllowSpring *s, double to, double stiff, double damp, double dt) {
    // Small steps, or a late picture would throw it across the screen.
    for (double left = fmin(dt, 0.1); left > 0; left -= 0.004) {
        const double d = fmin(left, 0.004);
        s->speed += ((to - s->is) * stiff - s->speed * damp) * d;
        s->is += s->speed * d;
    }
}
static inline bool allow_rests(const AllowSpring *s, double to, double within) { return fabs(s->is - to) < within && fabs(s->speed) < within * 20; }
