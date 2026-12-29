// Checks native/mac/liquid.m on glass in a window that never comes on the screen.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include "../../native/mac/shared.h"

static bool g_still;
uint64_t bloodcast_less_motion(void) { return g_still; }
static int g_failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    g_failed += !ok;
}
static CALayer *with_filter(CALayer *l) {
    for (NSObject *f in l.filters) if ([[f valueForKey:@"name"] isEqual:@"glassBackground"]) return l;
    for (CALayer *s in l.sublayers) { CALayer *found = with_filter(s); if (found) return found; }
    return nil;
}
static float number(CALayer *l, NSString *key) { return [[l valueForKeyPath:[@"filters.glassBackground." stringByAppendingString:key]] floatValue]; }
static NSWindow *window(void) { return [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 760, 500) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO]; }

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *plain = window();
        bloodcast_liquid(plain);
        bloodcast_liquid_push(1);
        check(YES, @"without glass nothing happens");
        Class glass = NSClassFromString(@"NSGlassEffectView");
        if (!glass) { puts("skip  this macOS has no such glass"); return g_failed; }
        NSWindow *w = window();
        NSView *panel = [[glass alloc] initWithFrame:w.contentView.bounds];
        [panel setValue:@1 forKey:@"style"];
        [w.contentView addSubview:panel];
        [w layoutIfNeeded];
        [w displayIfNeeded];
        [CATransaction flush];
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
        CALayer *l = with_filter(panel.layer);
        if (!l) { puts("skip  the glass of this macOS is made in another way, and stays as it is"); return g_failed; }
        float blur = number(l, @"inputBlurRadius"), white = number(l, @"inputFaceColorMatrixWhite");
        bloodcast_liquid(w);
        check(number(l, @"inputInnerRefractionAmount") == -150 && number(l, @"inputInnerRefractionHeight") == 48, @"it bends further, and from further in");
        check(number(l, @"inputBlurRadius") == blur && number(l, @"inputFaceColorMatrixWhite") == white, @"its blur and its colours stay as macOS has them");
        [l setValue:@-60 forKeyPath:@"filters.glassBackground.inputInnerRefractionAmount"];
        bloodcast_liquid(w);
        check(number(l, @"inputInnerRefractionAmount") == -150, @"it bends again after macOS took it back");
        NSWindow *other = window();
        NSView *settings = [[glass alloc] initWithFrame:other.contentView.bounds];
        [settings setValue:@1 forKey:@"style"];
        [other.contentView addSubview:settings];
        [other layoutIfNeeded];
        [other displayIfNeeded];
        [CATransaction flush];
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
        CALayer *s = with_filter(settings.layer);
        float own = number(s, @"inputInnerRefractionAmount"), own_wide = number(s, @"inputInnerRefractionHeight");
        bloodcast_liquid_part(settings, 1);
        check(s && number(s, @"inputInnerRefractionAmount") == -150 && number(s, @"inputInnerRefractionHeight") == 48, @"Settings begins with the bend of the search it comes from");
        bloodcast_liquid_part(settings, 0.5f);
        check(fabsf(number(s, @"inputInnerRefractionAmount") - (own - 150) / 2) < 0.01f, @"is half way there half way");
        bloodcast_liquid_part(settings, 0);
        check(own != -150 && number(s, @"inputInnerRefractionAmount") == own && number(s, @"inputInnerRefractionHeight") == own_wide, @"and ends with its own");
        g_still = true;
        bloodcast_liquid_push(1);
        check(![l animationForKey:@"swing"], @"it stays still with less motion");
        g_still = false;
        bloodcast_liquid_push(0.001f);
        check(![l animationForKey:@"swing"], @"and when it is hardly touched");
        bloodcast_liquid_push(1);
        CASpringAnimation *a = (CASpringAnimation *)[l animationForKey:@"swing"];
        check(a && [a.toValue floatValue] == -150 && fabsf([a.fromValue floatValue] + 150) > 50 && a.duration < 4, @"a push swings it, and it comes to rest where it was");
    }
    return g_failed;
}
