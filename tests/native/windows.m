// Checks that a window command never holds up the main thread, asks a silent app only once, and changes nothing after it was given up.
// The questions to other apps are answered here, by apps that do not exist, so no permission is needed and no window moves.
#import "../../native/mac/shared.h"
#import <ApplicationServices/ApplicationServices.h>
#include <objc/runtime.h>
#include <stdatomic.h>
#include "stand_ins.inc"

void bloodcast_window_ask(uint64_t what, uint64_t id, int64_t x, int64_t y, int64_t w, int64_t h);
uint64_t bloodcast_window_told(uint8_t *out, size_t cap);
void bloodcast_window_drop(void);
int64_t bloodcast_target(void) { return 0; }
enum { FRONT, MOVE, RAISE, MINIMIZE, FULL };

// An app that answers after `g_slow` seconds, or falls silent once it was asked `g_talks` times.
static _Atomic int g_asked, g_changes, g_talks = 1000;
static _Atomic double g_slow;
static _Atomic bool g_on_main;
static __thread float g_wait;
static CGPoint g_at = {10, 20};
static CGSize g_size = {300, 200};

static bool answers(void) {
    if (NSThread.isMainThread) g_on_main = true;
    bool hangs = atomic_fetch_add(&g_asked, 1) >= g_talks;
    // Without a patience of its own a question waits for 6 seconds.
    double wait = g_wait > 0 ? g_wait : 6, takes = hangs ? 1e3 : g_slow;
    g_wait = 0;
    [NSThread sleepForTimeInterval:MIN(wait, takes)];
    return takes < wait;
}
AXError AXUIElementSetMessagingTimeout(AXUIElementRef e, float s) { (void)e; g_wait = s; return kAXErrorSuccess; }
AXError AXUIElementCopyAttributeValue(AXUIElementRef e, CFStringRef name, CFTypeRef *value) {
    if (!answers()) return kAXErrorCannotComplete;
    if (CFEqual(name, kAXFocusedWindowAttribute)) *value = CFRetain(e);
    else if (CFEqual(name, kAXRoleAttribute)) *value = CFRetain(kAXWindowRole);
    else if (CFEqual(name, kAXPositionAttribute)) *value = AXValueCreate(kAXValueTypeCGPoint, &g_at);
    else if (CFEqual(name, kAXSizeAttribute)) *value = AXValueCreate(kAXValueTypeCGSize, &g_size);
    else return kAXErrorAttributeUnsupported;
    return kAXErrorSuccess;
}
AXError AXUIElementIsAttributeSettable(AXUIElementRef e, CFStringRef name, Boolean *may) { (void)e, (void)name; *may = true; return answers() ? kAXErrorSuccess : kAXErrorCannotComplete; }
AXError AXUIElementSetAttributeValue(AXUIElementRef e, CFStringRef name, CFTypeRef value) {
    (void)e;
    if (!answers()) return kAXErrorCannotComplete;
    g_changes++;
    if (CFEqual(name, kAXPositionAttribute)) AXValueGetValue(value, kAXValueTypeCGPoint, &g_at);
    if (CFEqual(name, kAXSizeAttribute)) AXValueGetValue(value, kAXValueTypeCGSize, &g_size);
    return kAXErrorSuccess;
}
AXError AXUIElementPerformAction(AXUIElementRef e, CFStringRef name) { (void)e, (void)name; g_changes++; return answers() ? kAXErrorSuccess : kAXErrorCannotComplete; }

// The windows on the screen, from the top: whose, how high they float, how wide and how clear they are.
static NSArray<NSArray<NSNumber *> *> *g_screen;
CFArrayRef CGWindowListCopyWindowInfo(CGWindowListOption option, CGWindowID above) {
    (void)option, (void)above;
    NSMutableArray *all = [NSMutableArray array];
    for (NSArray<NSNumber *> *w in g_screen) [all addObject:@{
        (__bridge NSString *)kCGWindowOwnerPID: w[0], (__bridge NSString *)kCGWindowLayer: w[1], (__bridge NSString *)kCGWindowAlpha: w[3],
        (__bridge NSString *)kCGWindowBounds: CFBridgingRelease(CGRectCreateDictionaryRepresentation(CGRectMake(0, 0, w[2].doubleValue, 300))),
    }];
    return CFBridgingRetain(all);
}

static double g_took, g_held;

// Has the main thread go on for `most` seconds, or until there is an answer. Keeps how long that took, and the longest time in which the thread stood still.
static NSString *told_within(double most) {
    double start = CFAbsoluteTimeGetCurrent(), before = start;
    g_held = 0;
    for (;;) {
        uint8_t out[4096];
        uint64_t n = bloodcast_window_told(out, sizeof out);
        double now = CFAbsoluteTimeGetCurrent();
        g_held = MAX(g_held, now - before);
        before = now;
        g_took = now - start;
        if (n || g_took > most) return n ? bloodcast_text_of(out, n) : nil;
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.005, true);
    }
}

static void expect(const char *what, bool ok) {
    if (ok) return;
    fprintf(stderr, "windows: FAILED %s (%.0f ms, stood still for %.0f ms, %d questions, %d changes)\n", what, g_took * 1e3, g_held * 1e3, g_asked, g_changes);
    exit(1);
}
static NSString *ask(uint64_t what, uint64_t id, CGRect to) {
    g_asked = 0, g_changes = 0;
    bloodcast_window_ask(what, id, (int64_t)to.origin.x, (int64_t)to.origin.y, (int64_t)to.size.width, (int64_t)to.size.height);
    return told_within(4);
}

int main(void) {
    @autoreleasepool {
        // Nobody has this number.
        CGRect app = CGRectMake(99999999, 0, 0, 0), to = CGRectMake(5, 6, 700, 500);
        NSString *said = ask(FRONT, 0, app);
        NSArray<NSString *> *lines = [said componentsSeparatedByString:@"\n"], *facts = lines.count > 1 ? [lines[1] componentsSeparatedByString:@"\t"] : @[];
        expect("the window in front is told", [lines[0] isEqual:@"done"] && facts.count == 7 && [facts[1] isEqual:@"10"] && [facts[4] isEqual:@"200"]);
        uint64_t window = strtoull(facts[0].UTF8String, NULL, 10);
        expect("a window goes where it is told to", [ask(MOVE, window, to) isEqual:@"done\n5\t6\t700\t500"] && g_changes == 3);
        expect("another window than the one in front does not", [ask(MOVE, window + 1, app) isEqual:@"refused"] && g_changes == 0);

        g_talks = 0;
        expect("a silent app is asked once", [ask(FRONT, 0, app) isEqual:@"silent"] && g_asked == 1 && g_took < 0.7);
        expect("and holds up nothing", g_held < 0.1);
        g_talks = 3;
        expect("so is one that falls silent", [ask(FRONT, 0, app) isEqual:@"silent"] && g_asked == 4 && g_took < 0.7);
        g_talks = 0;
        expect("it is not told to move after that", [ask(MOVE, window, to) isEqual:@"silent"] && g_asked == 1 && g_changes == 0 && g_held < 0.1);
        g_talks = 1000;
        g_slow = 0.1;
        expect("a slow app is waited for", [ask(FRONT, 0, app) hasPrefix:@"done"] && g_took > 0.3 && g_held < 0.1);

        g_changes = 0;
        bloodcast_window_ask(MINIMIZE, window, 0, 0, 0, 0);
        bloodcast_window_drop();
        expect("what was given up is not done", !told_within(0.4) && g_changes == 0);
        bloodcast_window_ask(FRONT, 0, 99999999, 0, 0, 0);
        bloodcast_window_ask(FULL, window, 0, 0, 0, 0);
        expect("and only the last command is told of", [told_within(4) isEqual:@"done"] && !told_within(0.7));
        expect("nothing is asked on the main thread", !g_on_main);

        // Two apps that run on every Mac: Finder has a Dock icon, the Dock itself has none.
        pid_t finder = [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.finder"].firstObject.processIdentifier;
        pid_t dock = [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.dock"].firstObject.processIdentifier;
        if (finder && dock) {
            g_screen = @[@[@(getpid()), @3, @700, @1], @[@(finder), @0, @1, @1], @[@(dock), @0, @500, @1], @[@(finder), @0, @500, @1]];
            expect("the app behind is the one with the first real window", bloodcast_app_behind().processIdentifier == finder);
            g_screen = @[@[@(finder), @0, @500, @0], @[@(getpid()), @0, @500, @1], @[@(finder), @0, @500, @1]];
            expect("none is behind our own Settings", !bloodcast_app_behind());
            g_screen = @[];
            expect("and none on an empty desktop", !bloodcast_app_behind());
        }
    }
    puts("windows ok");
}
