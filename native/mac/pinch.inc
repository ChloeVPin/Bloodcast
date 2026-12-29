// Tells when four or five fingers on a trackpad come together or spread, from where each of them is. It knows nothing of macOS, so that
// tests/native/pinch.m can move made-up fingers.
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#define PINCH_MOST 5

typedef struct { int32_t finger; float x, y; } PinchTouch; // In the same unit both ways.

typedef struct {
    int32_t fingers[PINCH_MOST];
    int count;
    float widest, closest;  // How far they were from their middle, on average.
    double wide_at, close_at; // When that was, in seconds.
    float wide_x, wide_y, close_x, close_y; // Where their middle was then.
    float last, x, y;       // How far they were in the frame before, and their middle.
    bool done;      // It was told, and all fingers have to leave before the next one.
} Pinch;

// They have to come this much closer, within this many seconds. A quick pinch takes a fifth of a second, and the fingers leave
// when they have come only a quarter closer.
#define PINCH_TO 0.86f
#define PINCH_WITHIN 0.8
// In a swipe they come a little closer too, but the whole hand goes further than this many times as much.
#define PINCH_ALONG 2.5f
// Fingers that are never further apart than this, in widths of the trackpad, only tremble.
#define PINCH_FROM 0.09f

enum { PINCH_NONE, PINCH_TOGETHER, PINCH_APART };

// Takes one frame, and tells once what the fingers did.
static int pinch_frame(Pinch *p, const PinchTouch *touches, int count, double now) {
    if (count == 0) { memset(p, 0, sizeof *p); return PINCH_NONE; }
    // A palm that comes along for a moment is no finger.
    if (p->done || count > PINCH_MOST) return PINCH_NONE;
    // It takes four to begin. Close together, two of them may be taken for one.
    if (count < (p->count ? 3 : 4)) { p->count = 0; return PINCH_NONE; }
    float x = 0, y = 0, apart = 0;
    for (int i = 0; i < count; i++) x += touches[i].x / (float)count, y += touches[i].y / (float)count;
    for (int i = 0; i < count; i++) apart += hypotf(touches[i].x - x, touches[i].y - y) / (float)count;
    bool same = p->count == count;
    for (int i = 0; same && i < count; i++) {
        bool was = false;
        for (int j = 0; j < count; j++) was |= p->fingers[j] == touches[i].finger;
        same = was;
    }
    if (!same) {
        // With a finger more or less, the middle jumps. That is no movement, so what they did before goes on from here.
        const float jump = p->count && p->last > 0 ? apart / p->last : 0;
        if (jump > 0) {
            p->widest *= jump, p->closest *= jump;
            p->wide_x += x - p->x, p->wide_y += y - p->y, p->close_x += x - p->x, p->close_y += y - p->y;
        } else p->widest = -1, p->closest = INFINITY;
        p->count = count;
        for (int i = 0; i < count; i++) p->fingers[i] = touches[i].finger;
    }
    p->last = apart, p->x = x, p->y = y;
    if (apart > p->widest || now - p->wide_at > PINCH_WITHIN) p->widest = apart, p->wide_at = now, p->wide_x = x, p->wide_y = y;
    if (apart < p->closest || now - p->close_at > PINCH_WITHIN) p->closest = apart, p->close_at = now, p->close_x = x, p->close_y = y;
    int did = PINCH_NONE;
    if (p->widest >= PINCH_FROM && apart <= p->widest * PINCH_TO && hypotf(x - p->wide_x, y - p->wide_y) <= (p->widest - apart) * PINCH_ALONG) did = PINCH_TOGETHER;
    else if (apart >= PINCH_FROM && p->closest <= apart * PINCH_TO && hypotf(x - p->close_x, y - p->close_y) <= (apart - p->closest) * PINCH_ALONG) did = PINCH_APART;
    p->done = did != PINCH_NONE;
    return did;
}
