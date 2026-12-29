// The glass of the palette bends what is behind it like water, and swings when it is moved or scrolled.
//
// macOS bends only the outer 20 points, and has no public way to ask for more. The numbers are in the filter of the
// layer that takes in what is behind the glass. When another macOS has none of this, the glass stays as macOS makes it.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

// How far it bends, and over how many points from the edge. Wider than this shows a crease in the corners.
#define BEND -150.0f
#define BEND_WIDE 48.0f
// How much of the bend goes when it is pushed hard, and the spring that brings it back in about three seconds.
#define GIVE 0.9f
#define STIFF 70.0
#define DAMP 5.0

static NSString *const AMOUNT = @"inputInnerRefractionAmount", *const WIDE = @"inputInnerRefractionHeight";
static __weak NSWindow *g_window;
static __weak CALayer *g_behind;

static NSString *in_filter(NSString *key) { return [@"filters.glassBackground." stringByAppendingString:key]; }

// The layer below `l` whose glass has both numbers.
static CALayer *layer_behind(CALayer *l) {
    for (NSObject *f in l.filters) {
        if (![f respondsToSelector:NSSelectorFromString(@"inputKeys")] || ![[f valueForKey:@"name"] isEqual:@"glassBackground"]) continue;
        NSArray *keys = [f valueForKey:@"inputKeys"];
        if ([keys containsObject:AMOUNT] && [keys containsObject:WIDE]) return l;
    }
    for (CALayer *s in l.sublayers) {
        CALayer *found = layer_behind(s);
        if (found) return found;
    }
    return nil;
}

static NSView *panel_in(NSView *v) {
    if ([v.className isEqualToString:@"NSGlassEffectView"]) return v;
    for (NSView *s in v.subviews) {
        NSView *found = panel_in(s);
        if (found) return found;
    }
    return nil;
}

static void set_bend(CALayer *l, float amount, float wide) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [l setValue:@(amount) forKeyPath:in_filter(AMOUNT)];
    [l setValue:@(wide) forKeyPath:in_filter(WIDE)];
    [CATransaction commit];
}

// macOS writes its own numbers again when the window becomes active or its look changes.
static void bend(void) {
    CALayer *l = g_behind;
    if (!l || ([[l valueForKeyPath:in_filter(AMOUNT)] floatValue] == BEND && [[l valueForKeyPath:in_filter(WIDE)] floatValue] == BEND_WIDE)) return;
    set_bend(l, BEND, BEND_WIDE);
}

void bloodcast_liquid_part(NSView *v, float share) {
    static __weak CALayer *of;
    static float amount, wide;
    CALayer *l = layer_behind(v.layer);
    if (!l) return;
    if (l != of) {
        of = l;
        amount = [[l valueForKeyPath:in_filter(AMOUNT)] floatValue];
        wide = [[l valueForKeyPath:in_filter(WIDE)] floatValue];
    }
    set_bend(l, amount + (BEND - amount) * share, wide + (BEND_WIDE - wide) * share);
}

void bloodcast_liquid_push(float by) {
    CALayer *l = g_behind;
    if (!l || fabsf(by) < 0.01f || bloodcast_less_motion()) return;
    static CFTimeInterval last;
    static float held;
    CFTimeInterval now = CACurrentMediaTime();
    // Many small pushes, as a scroll sends them, add up while they follow each other.
    held = fminf(1, fmaxf(-1, held * (float)exp((last - now) * 5) + by));
    last = now;
    NSNumber *shown = [l.presentationLayer valueForKeyPath:in_filter(AMOUNT)];
    float from = shown ? shown.floatValue : BEND;
    CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:in_filter(AMOUNT)];
    a.fromValue = @(from + (BEND * (1 - GIVE * held) - from) * 0.7f);
    a.toValue = @(BEND);
    a.stiffness = STIFF;
    a.damping = DAMP;
    a.duration = a.settlingDuration;
    [l addAnimation:a forKey:@"swing"];
}

static void follow_moves(void) {
    static bool follows;
    if (follows) return;
    follows = true;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskScrollWheel handler:^NSEvent *(NSEvent *e) {
        if (e.window && e.window == g_window) bloodcast_liquid_push((float)e.scrollingDeltaY * 0.02f);
        return e;
    }];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:NSWindowDidMoveNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        static NSPoint was;
        NSWindow *w = n.object;
        if (w != g_window) return;
        NSPoint is = w.frame.origin;
        // Only while it is dragged. Bloodcast moves it too, to where it opens.
        if (NSEvent.pressedMouseButtons & 1) bloodcast_liquid_push((float)hypot(is.x - was.x, is.y - was.y) * 0.012f);
        was = is;
    }];
    for (NSNotificationName name in @[NSWindowDidBecomeKeyNotification, NSWindowDidResignKeyNotification]) {
        [center addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *n) {
            if (n.object == g_window) dispatch_async(dispatch_get_main_queue(), ^{ bend(); });
        }];
    }
}

void bloodcast_liquid(NSWindow *w) {
    if (!g_behind || g_window != w) {
        g_window = w;
        g_behind = layer_behind(panel_in(w.contentView.superview).layer);
        if (g_behind) follow_moves();
    }
    bend();
}
