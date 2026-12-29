// The pinch with four fingers that shows the apps, and the spread that puts them away. macOS tells apps only of touches over their own windows, so this asks
// MultitouchSupport, a private framework that is looked up at run time: without it, or when it changes, there is no pinch and
// nothing else is lost. It only runs while the setting is on. Where the fingers are is never kept.
#import "shared.h"
#import <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <os/lock.h>
#include "pinch.inc"

typedef void *Pad;
// One finger, as the framework lays it out.
typedef struct {
    int32_t frame;
    double at;
    int32_t finger, state, unknown[2];
    float x, y, speed_x, speed_y; // From 0 to 1, from the lower left.
    float size;
    int32_t more;
    float angle, major, minor;
    float mm_x, mm_y, mm_speed_x, mm_speed_y;
    int32_t rest[2];
    float density;
} Touch;
_Static_assert(sizeof(Touch) == 96, "The framework steps from one finger to the next by this");
// From a finger that touches down to one that is about to leave. The others only hover.
enum { TOUCH_DOWN = 3, TOUCH_LEAVES = 5 };

typedef int (*Frame)(Pad, const Touch *, int, double, int);
static CFArrayRef (*pads_list)(void);
static void (*pad_hear)(Pad, Frame);
static void (*pad_ignore)(Pad, Frame);
static int (*pad_start)(Pad, int);
static int (*pad_stop)(Pad);
static int (*pad_size)(Pad, int *, int *);

static CFArrayRef g_pads;
static bool g_on, g_again;
static int g_pinched;
// The frames come on a thread of the framework's.
static os_unfair_lock g_lock = OS_UNFAIR_LOCK_INIT;
static struct { Pad pad; float tall; Pinch pinch; } g_each[4];

static bool find_framework(void) {
    static dispatch_once_t once;
    static bool there;
    dispatch_once(&once, ^{
        void *lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY);
        if (!lib) return;
        pads_list = (CFArrayRef (*)(void))dlsym(lib, "MTDeviceCreateList");
        pad_hear = (void (*)(Pad, Frame))dlsym(lib, "MTRegisterContactFrameCallback");
        pad_ignore = (void (*)(Pad, Frame))dlsym(lib, "MTUnregisterContactFrameCallback");
        pad_start = (int (*)(Pad, int))dlsym(lib, "MTDeviceStart");
        pad_stop = (int (*)(Pad))dlsym(lib, "MTDeviceStop");
        pad_size = (int (*)(Pad, int *, int *))dlsym(lib, "MTDeviceGetSensorSurfaceDimensions");
        there = pads_list && pad_hear && pad_ignore && pad_start && pad_stop && pad_size;
    });
    return there;
}

static int frame(Pad pad, const Touch *touches, int count, double at, int number) {
    (void)number;
    PinchTouch down[PINCH_MOST];
    int n = 0;
    bool many = false;
    int did = PINCH_NONE;
    for (int i = 0; touches && i < count; i++) {
        if (touches[i].state < TOUCH_DOWN || touches[i].state > TOUCH_LEAVES) continue;
        if (n == PINCH_MOST) { many = true; break; }
        down[n++] = (PinchTouch){touches[i].finger, touches[i].x, touches[i].y};
    }
    os_unfair_lock_lock(&g_lock);
    for (size_t i = 0; i < sizeof g_each / sizeof *g_each; i++) {
        if (g_each[i].pad != pad) continue;
        for (int f = 0; f < n; f++) down[f].y *= g_each[i].tall;
        // A whole hand is no pinch.
        did = pinch_frame(&g_each[i].pinch, down, many ? PINCH_MOST + 1 : n, at);
        break;
    }
    os_unfair_lock_unlock(&g_lock);
    if (did) dispatch_async(dispatch_get_main_queue(), ^{
        if (!g_on) return;
        g_pinched = did;
        bloodcast_wake_loop();
    });
    return 0;
}

static void let_go(void) {
    CFArrayRef pads = g_pads;
    g_pads = NULL;
    if (!pads) return;
    os_unfair_lock_lock(&g_lock);
    memset(g_each, 0, sizeof g_each);
    os_unfair_lock_unlock(&g_lock);
    for (CFIndex i = 0; i < CFArrayGetCount(pads); i++) {
        Pad pad = (Pad)CFArrayGetValueAtIndex(pads, i);
        pad_ignore(pad, frame);
        pad_stop(pad);
    }
    // Its thread may be in the middle of a frame.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ CFRelease(pads); });
}

static void take_hold(void) {
    let_go();
    if (!g_on || !(g_pads = pads_list())) return;
    const CFIndex count = MIN(CFArrayGetCount(g_pads), (CFIndex)(sizeof g_each / sizeof *g_each));
    os_unfair_lock_lock(&g_lock);
    for (CFIndex i = 0; i < count; i++) {
        int wide = 0, tall = 0;
        g_each[i].pad = (Pad)CFArrayGetValueAtIndex(g_pads, i);
        pad_size(g_each[i].pad, &wide, &tall);
        g_each[i].tall = wide > 0 && tall > 0 ? (float)tall / (float)wide : 0.62f;
    }
    os_unfair_lock_unlock(&g_lock);
    for (CFIndex i = 0; i < count; i++) {
        Pad pad = (Pad)CFArrayGetValueAtIndex(g_pads, i);
        pad_hear(pad, frame);
        pad_start(pad, 0);
    }
}

// A trackpad that was just connected, or a Mac that just woke up, needs a moment.
static void soon_again(void) {
    if (g_again || !g_on) return;
    g_again = true;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ g_again = false; take_hold(); });
}

static void pads_changed(void *context, io_iterator_t found) {
    (void)context;
    bool any = false;
    for (io_object_t pad; (pad = IOIteratorNext(found)); any = true) IOObjectRelease(pad);
    if (any) soon_again();
}

static void watch_pads(void) {
    static IONotificationPortRef port;
    if (port) return;
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidWakeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { (void)n; soon_again(); }];
    port = IONotificationPortCreate(kIOMainPortDefault);
    if (!port) return;
    IONotificationPortSetDispatchQueue(port, dispatch_get_main_queue());
    static io_iterator_t come, gone;
    // Those that are there already come first, and have to be taken before any other is told of.
    if (IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching("AppleMultitouchDevice"), pads_changed, NULL, &come) == KERN_SUCCESS) for (io_object_t pad; (pad = IOIteratorNext(come));) IOObjectRelease(pad);
    if (IOServiceAddMatchingNotification(port, kIOTerminatedNotification, IOServiceMatching("AppleMultitouchDevice"), pads_changed, NULL, &gone) == KERN_SUCCESS) for (io_object_t pad; (pad = IOIteratorNext(gone));) IOObjectRelease(pad);
}

// Whether there is a trackpad whose touches can be told.
uint64_t bloodcast_can_pinch(void) {
    if (!find_framework()) return 0;
    if (g_pads && CFArrayGetCount(g_pads) > 0) return 1;
    CFArrayRef pads = pads_list();
    const bool any = pads && CFArrayGetCount(pads) > 0;
    if (pads) CFRelease(pads);
    return any;
}

// Listens for the pinch from now on, or stops.
void bloodcast_watch_pinch(uint64_t on) {
    if ((on != 0) == g_on || !find_framework()) return;
    g_on = on != 0;
    g_pinched = PINCH_NONE;
    if (g_on) watch_pads();
    take_hold();
}

// What four fingers did since this was asked last: 1 when they came together, 2 when they spread, or 0.
uint64_t bloodcast_pinched(void) {
    const int did = g_pinched;
    g_pinched = PINCH_NONE;
    return (uint64_t)did;
}
