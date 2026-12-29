// Checks native/mac/pinch.inc with fingers that are made up.
#include <stdio.h>
#include "../../native/mac/pinch.inc"

static int g_failed;
static void check(bool ok, const char *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what);
    g_failed += !ok;
}

// Moves `count` fingers for `seconds`, 100 frames in each, from `from` to `to` away from their middle, which goes `along` to the
// right. Returns how many of a kind that were, which is `g_kind`.
static int g_kind = PINCH_TOGETHER;
static int move(Pinch *p, int count, float from, float to, float along, double seconds, double *now) {
    int told = 0;
    const int frames = (int)(seconds * 100);
    for (int f = 0; f <= frames; f++, *now += 0.01) {
        const float done = (float)f / (float)frames, apart = from + (to - from) * done;
        PinchTouch t[6];
        for (int i = 0; i < count; i++) {
            const float turn = 6.2832f * (float)i / (float)count;
            // The framework may tell of them in another order.
            t[(i + f) % count] = (PinchTouch){i + 1, 0.5f + along * done + apart * cosf(turn), 0.3f + apart * sinf(turn)};
        }
        told += pinch_frame(p, t, count, *now) == g_kind;
    }
    return told;
}
static void lift(Pinch *p, double *now) { pinch_frame(p, NULL, 0, *now += 0.01); }

int main(void) {
    Pinch p = {0};
    double now = 100;
    check(move(&p, 4, 0.25f, 0.08f, 0, 0.3, &now) == 1, "four fingers that come together are a pinch, told once");
    check(move(&p, 4, 0.08f, 0.25f, 0, 0.3, &now) + move(&p, 4, 0.25f, 0.08f, 0, 0.3, &now) == 0, "and not again before they leave");
    lift(&p, &now);
    check(move(&p, 4, 0.25f, 0.08f, 0, 0.3, &now) == 1, "but once more after that");
    lift(&p, &now);
    check(move(&p, 5, 0.25f, 0.08f, 0, 0.3, &now) == 1, "five do it too");
    lift(&p, &now);
    check(move(&p, 2, 0.25f, 0.05f, 0, 0.3, &now) + move(&p, 3, 0.25f, 0.05f, 0, 0.3, &now) == 0, "two or three do not");
    lift(&p, &now);
    check(move(&p, 6, 0.25f, 0.05f, 0, 0.3, &now) == 0, "nor does a whole hand");
    lift(&p, &now);
    check(move(&p, 4, 0.08f, 0.3f, 0, 0.3, &now) == 0, "spreading them is no pinch");
    lift(&p, &now);
    g_kind = PINCH_APART;
    check(move(&p, 4, 0.08f, 0.25f, 0, 0.3, &now) == 1, "but a spread, told once");
    lift(&p, &now);
    check(move(&p, 4, 0.25f, 0.08f, 0, 0.3, &now) + move(&p, 4, 0.08f, 0.25f, 0, 0.3, &now) == 0, "and a pinch is none, nor what follows before they leave");
    lift(&p, &now);
    check(move(&p, 3, 0.08f, 0.3f, 0, 0.3, &now) + move(&p, 4, 0.18f, 0.2f, 0.4f, 0.3, &now) == 0, "nor three fingers, or a swipe");
    lift(&p, &now);
    check(move(&p, 4, 0.15f, 0.25f, 0, 4, &now) == 0, "nor a hand that slowly opens");
    g_kind = PINCH_TOGETHER;
    lift(&p, &now);
    check(move(&p, 4, 0.2f, 0.18f, 0.4f, 0.3, &now) == 0, "nor is a swipe");
    lift(&p, &now);
    check(move(&p, 4, 0.25f, 0.15f, 0, 4, &now) == 0, "nor a hand that slowly settles");
    lift(&p, &now);
    check(move(&p, 4, 0.08f, 0.04f, 0, 0.3, &now) == 0, "nor fingers that were close all along");
    lift(&p, &now);
    check(move(&p, 4, 0.245f, 0.195f, 0.04f, 0.16, &now) == 1, "a flick, in which they leave before they meet, is one");
    lift(&p, &now);
    check(move(&p, 4, 0.24f, 0.19f, 0.35f, 0.3, &now) == 0, "but no swipe, in which they come closer on the way");
    lift(&p, &now);
    g_kind = PINCH_APART;
    check(move(&p, 4, 0.16f, 0.21f, 0.04f, 0.16, &now) == 1, "and a flick apart is a spread");
    lift(&p, &now);
    g_kind = PINCH_TOGETHER;
    check(move(&p, 4, 0.25f, 0.12f, 0, 1.4, &now) == 1, "a slow one counts too");
    lift(&p, &now);
    // Halfway, the thumb and a finger are taken for one.
    int told = move(&p, 4, 0.25f, 0.225f, 0, 0.1, &now);
    check(told == 0 && move(&p, 3, 0.225f, 0.14f, 0, 0.1, &now) == 1, "and one in which two fingers become one");
    lift(&p, &now);
    // Three close ones and a thumb far off: when that leaves, the rest is closer together.
    PinchTouch hand[] = {{1, 0.5f, 0.5f}, {2, 0.55f, 0.5f}, {3, 0.6f, 0.5f}, {4, 0.55f, 0.45f}, {5, 0.1f, 0.1f}};
    check(!pinch_frame(&p, hand, 5, now += 0.01) && !pinch_frame(&p, hand, 4, now += 0.01) && !pinch_frame(&p, hand, 4, now += 0.01), "nor a finger that leaves");
    return g_failed > 0;
}
