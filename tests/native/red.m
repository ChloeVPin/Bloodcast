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

static int g_failed, g_red, g_other, g_turns;
// The most and the least red that the rail showed since that last turned, and which way it went.
static CGFloat g_most, g_least;
static int g_way;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); g_failed += !ok; }
// Lays what is in the rail over `on`, which is what is behind the switch at first.
static void count(CALayer *over, CGFloat on[3]) {
    for (CALayer *l in over.sublayers) {
        NSColor *n = l.backgroundColor ? [[NSColor colorWithCGColor:l.backgroundColor] colorUsingColorSpace:NSColorSpace.sRGBColorSpace] : nil;
        CGFloat c[4] = { 0 };
        [n getRed:&c[0] green:&c[1] blue:&c[2] alpha:&c[3]];
        // Any mix of our red and a gray has the most red, and a little more blue than green.
        const CGFloat more = c[0] - c[1];
        if (c[3] > 0.02 && MAX(c[0], MAX(c[1], c[2])) - MIN(c[0], MIN(c[1], c[2])) > 0.02) { if (more > 0 && c[2] >= c[1] - 0.01 && c[2] - c[1] < 0.25 * more) g_red++; else g_other++; }
        if (l.bounds.size.width > 1.8 * l.bounds.size.height) for (int i = 0; i < 3; i++) on[i] += (c[i] - on[i]) * c[3];
        count(l, on);
    }
}
// A color that goes and comes back is seen as a flicker.
static void watch(CGFloat red) {
    g_most = MAX(g_most, red), g_least = MIN(g_least, red);
    if (g_way >= 0 && red < g_most - 0.02) g_turns += g_way > 0, g_way = -1, g_least = red;
    else if (g_way <= 0 && red > g_least + 0.02) g_turns += g_way < 0, g_way = 1, g_most = red;
}
static void wait_for(double seconds) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }
static void moved(NSString *what, double seconds, BOOL on, void (^move)(void)) {
    g_red = g_other = g_turns = g_way = 0;
    g_most = -100, g_least = 100;
    move();
    wait_for(seconds);
    check(g_other == 0 && g_turns == 0 && (g_red > 0) == on, [NSString stringWithFormat:@"%@: red %d times, another color %d times, back and forth %d times", what, g_red, g_other, g_turns]);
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
            CFRunLoopObserverRef o = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting | kCFRunLoopExit, true, 2000001, ^(CFRunLoopObserverRef r, CFRunLoopActivity a) { (void)r, (void)a; CGFloat on[3] = { 0.5, 0.5, 0.5 }; count(s.layer, on); watch(on[0] - on[1]); });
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
        // On the way to off as much red goes as macOS takes of its own color, also when that is a gray.
        const CGFloat macs[][3] = { { 0, 122 / 255.0, 1 }, { 1, 198 / 255.0, 0 }, { 0.55, 0.55, 0.55 } };
        for (int m = 0; m < 3; m++) for (int gray = 0; gray < 2; gray++) {
            CGFloat last = 2;
            BOOL ok = YES;
            for (int i = 0; i <= 50; i++) {
                const CGFloat off = i / 50.0, *mac = macs[m];
                CGColorRef in = CGColorCreateSRGB(mac[0] + (gray - mac[0]) * off, mac[1] + (gray - mac[1]) * off, mac[2] + (gray - mac[2]) * off, 1 - 0.9 * off), out = reddened(in, mac, gray);
                const CGFloat *is = CGColorGetComponents(out ?: in), red = is[0] - is[1];
                for (int c = 0; c < 3; c++) ok &= fabs(is[c] - (kRed[c] + (gray - kRed[c]) * off)) < 0.01;
                ok &= red < last && is[3] == CGColorGetComponents(in)[3];
                last = red;
                CGColorRelease(in);
                CGColorRelease(out);
            }
            check(ok, [NSString stringWithFormat:@"our red goes evenly to %@, on a Mac whose color is %.0f %.0f %.0f", gray ? @"white" : @"black", macs[m][0] * 255, macs[m][1] * 255, macs[m][2] * 255]);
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
