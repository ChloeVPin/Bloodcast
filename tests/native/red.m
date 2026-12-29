// Checks that a switch is never blue, however it is moved, in a window that nobody can see.
#include "../../native/mac/red.m"

@interface Front : NSWindow
@end
// As if it was the window in front: in one behind, macOS takes the color out.
@implementation Front
- (BOOL)isKeyWindow { return YES; }
- (BOOL)isMainWindow { return YES; }
- (BOOL)hasKeyAppearance { return YES; }
- (BOOL)_hasActiveAppearance { return YES; }
- (BOOL)_hasKeyAppearance { return YES; }
- (BOOL)_hasActiveControls { return YES; }
@end

static int g_failed, g_red, g_other;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); g_failed += !ok; }
static void count(CALayer *over) {
    for (CALayer *l in over.sublayers) {
        CGFloat alpha = 0;
        const bool rail = l.bounds.size.width > 1.8 * l.bounds.size.height;
        if (is_lit(l.backgroundColor, rail, &alpha)) g_other += alpha > 0.02;
        else if (l.backgroundColor && rail && CGColorGetNumberOfComponents(l.backgroundColor) == 4 && CGColorGetComponents(l.backgroundColor)[0] > 0.5 && CGColorGetComponents(l.backgroundColor)[1] < 0.2) g_red++;
        count(l);
    }
}
static void wait_for(double seconds) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }
static void moved(NSString *what, double seconds, BOOL on, void (^move)(void)) {
    g_red = g_other = 0;
    move();
    wait_for(seconds);
    check(g_other == 0 && (g_red > 0) == on, [NSString stringWithFormat:@"%@: red %d times, another color %d times", what, g_red, g_other]);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication].activationPolicy = NSApplicationActivationPolicyAccessory;
        const NSPoint at = NSScreen.mainScreen.frame.origin;
        Front *w = [[Front alloc] initWithContentRect:NSMakeRect(at.x + 50, at.y + 50, 200, 100) styleMask:0 backing:NSBackingStoreBuffered defer:NO];
        w.alphaValue = 0;
        w.ignoresMouseEvents = YES;
        w.contentView.wantsLayer = YES;
        if (@available(macOS 26.0, *)) for (NSAppearanceName look in @[NSAppearanceNameDarkAqua, NSAppearanceNameAqua]) {
            w.appearance = [NSAppearance appearanceNamed:look];
            BloodcastRedSwitch *s = [BloodcastRedSwitch new];
            s.controlSize = NSControlSizeSmall;
            s.frame = NSMakeRect(20, 20, s.fittingSize.width, s.fittingSize.height);
            [w.contentView addSubview:s];
            [w orderBack:nil];
            // What is there when Core Animation has just shown it.
            CFRunLoopObserverRef o = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting | kCFRunLoopExit, true, 2000001, ^(CFRunLoopObserverRef r, CFRunLoopActivity a) { (void)r, (void)a; count(s.layer); });
            CFRunLoopAddObserver(CFRunLoopGetMain(), o, kCFRunLoopCommonModes);
            NSString *in = look == NSAppearanceNameAqua ? @"light" : @"dark";
            moved([in stringByAppendingString:@", off"], 0.2, NO, ^{});
            moved([in stringByAppendingString:@", it slides on"], 0.6, YES, ^{ s.animator.state = NSControlStateValueOn; });
            moved([in stringByAppendingString:@", held"], 0.4, YES, ^{ s.highlighted = YES; });
            s.highlighted = NO;
            wait_for(0.4);
            moved([in stringByAppendingString:@", it slides off"], 0.6, YES, ^{ s.animator.state = NSControlStateValueOff; });
            moved([in stringByAppendingString:@", on at once"], 0.2, YES, ^{ s.state = NSControlStateValueOn; });
            CFRunLoopObserverInvalidate(o);
            CFRelease(o);
            [s removeFromSuperview];
        }
        wait_for(0.1);
        check(!g_watch, @"without a switch nothing is watched");
        // How it is done before macOS 26: each color through the filter.
        CIFilter *f = filter();
        if (f) {
            NSColor *accent = NSColor.controlAccentColor;
            const struct { NSColor *in; int out[3]; } all[] = { { accent, { 200, 21, 47 } }, { NSColor.whiteColor, { 255, 255, 255 } }, { [NSColor colorWithSRGBRed:0.5 green:0.5 blue:0.5 alpha:1], { 128, 128, 128 } } };
            for (int i = 0; i < 3; i++) {
                uint8_t px[4] = { 0 };
                [f setValue:[[CIImage imageWithColor:[[CIColor alloc] initWithColor:all[i].in]] imageByCroppingToRect:CGRectMake(0, 0, 4, 4)] forKey:kCIInputImageKey];
                CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
                [[CIContext context] render:f.outputImage toBitmap:px rowBytes:4 bounds:CGRectMake(1, 1, 1, 1) format:kCIFormatRGBA8 colorSpace:srgb];
                CGColorSpaceRelease(srgb);
                BOOL ok = YES;
                for (int j = 0; j < 3; j++) ok &= abs(px[j] - all[i].out[j]) < 3;
                check(ok, [NSString stringWithFormat:@"the filter for an older macOS gives %d %d %d", px[0], px[1], px[2]]);
            }
        }
    }
    return g_failed > 0;
}
