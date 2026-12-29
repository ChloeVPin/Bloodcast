// The switch of macOS in the red of Bloodcast. macOS has no color for a switch, so this one is painted over as macOS lays it,
// before it is shown. All else is the system's own: how it slides, the glass under the finger, keyboard and VoiceOver.
#import "shared.h"
#import <CoreImage/CoreImage.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

// INK_BRAND in art.blood.
static const CGFloat kRed[] = { 200 / 255.0, 21 / 255.0, 47 / 255.0 };
static NSHashTable<BloodcastRedSwitch *> *g_shown;
static CFRunLoopObserverRef g_watch;

// `c` with as much of our red in it as it has of `accent`, the color of the Mac, or NULL when it has none. On its way to off
// macOS blends that into a faint white or black, and a switch that dropped our red at some point would go dark and light again.
static CGColorRef reddened(CGColorRef c, const CGFloat accent[3], CGFloat gray) CF_RETURNS_RETAINED {
    NSColor *n = c ? [[NSColor colorWithCGColor:c] colorUsingColorSpace:NSColorSpace.sRGBColorSpace] : nil;
    if (!n) return NULL;
    CGFloat is[4], part = 0, most = 0;
    [n getRed:&is[0] green:&is[1] blue:&is[2] alpha:&is[3]];
    const CGFloat pale = (accent[0] + accent[1] + accent[2]) / 3;
    for (int i = 0; i < 3; i++) part += is[i] * (accent[i] - pale), most += (accent[i] - pale) * (accent[i] - pale);
    if (most > 0.001) part /= most;
    else {
        // The color of the Mac may be a gray too. It is told by how far it is from the one of a switch that is off.
        if (gray < 0) return NULL;
        part = (gray - is[1]) / (gray - accent[1]);
        if (part > 1.05) return NULL;
    }
    if (fabs(part) < 0.004) return NULL;
    // The rest is the gray that it goes to. It swings a little too far there, which leaves less than nothing of the color.
    const CGFloat red = MIN(MAX(part, 0), 1), rest = part < 0.99 ? MIN(MAX(((is[0] + is[1] + is[2]) / 3 - part * pale) / (1 - part), 0), 1) : 0;
    for (int i = 0; i < 3; i++) is[i] = red * kRed[i] + (1 - red) * rest;
    return CGColorCreateSRGB(is[0], is[1], is[2], is[3]);
}

static void redden(CALayer *over, const CGFloat accent[3], CGFloat gray) {
    static char ours;
    for (CALayer *l in over.sublayers) {
        const CGColorRef is = l.backgroundColor, was = (__bridge CGColorRef)objc_getAssociatedObject(l, &ours);
        // The knob is not as long as the rail for its height.
        CGColorRef red = is && !(was && CGColorEqualToColor(is, was)) ? reddened(is, accent, l.bounds.size.width > 1.8 * l.bounds.size.height ? gray : -1) : NULL;
        if (red) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            l.backgroundColor = red;
            [CATransaction commit];
            objc_setAssociatedObject(l, &ours, (__bridge id)red, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CGColorRelease(red);
        }
        redden(l, accent, gray);
    }
}

static CGFloat linear(CGFloat c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); }

// Before macOS 26 a switch is a picture. This turns the color of the Mac into our red and leaves every gray as it is.
static CIFilter *filter(void) {
    NSColor *accent = [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    CGFloat from[] = { linear(accent.redComponent), linear(accent.greenComponent), linear(accent.blueComponent) }, much = 0;
    const CGFloat gray = (from[0] + from[1] + from[2]) / 3;
    for (int i = 0; i < 3; i++) much += (from[i] - gray) * (from[i] - gray);
    if (much < 0.001) return nil;
    CIFilter *f = [CIFilter filterWithName:@"CIColorMatrix"];
    NSString *const rows[] = { @"inputRVector", @"inputGVector", @"inputBVector" };
    for (int i = 0; i < 3; i++) {
        CGFloat row[3];
        for (int j = 0; j < 3; j++) row[j] = (i == j) + (linear(kRed[i]) - from[i]) * (from[j] - gray) / much;
        [f setValue:[CIVector vectorWithX:row[0] Y:row[1] Z:row[2] W:0] forKey:rows[i]];
    }
    return f;
}

@implementation BloodcastRedSwitch
- (void)paint {
    if (@available(macOS 26.0, *)) {
        __block NSColor *mac;
        [self.effectiveAppearance performAsCurrentDrawingAppearance:^{ mac = [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace]; }];
        CGFloat accent[4];
        [mac getRed:&accent[0] green:&accent[1] blue:&accent[2] alpha:&accent[3]];
        const BOOL dark = [[self.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua];
        // In a window behind nothing has a color, but a gray.
        redden(self.layer, accent, !(self.window.isKeyWindow || self.window.isMainWindow) ? -1 : dark ? 1 : 0);
    }
}
- (void)setState:(NSControlStateValue)state { [super setState:state]; [self paint]; }
- (void)layout { [super layout]; [self paint]; }
- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    if (@available(macOS 26.0, *)) return;
    self.wantsLayer = self.layerUsesCoreImageFilters = YES;
    CIFilter *f = filter();
    self.contentFilters = f ? @[f] : @[];
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!g_shown) g_shown = [NSHashTable weakObjectsHashTable];
    if (self.window) [g_shown addObject:self]; else [g_shown removeObject:self];
    if (!self.window) return;
    [self viewDidChangeEffectiveAppearance];
    if (@available(macOS 26.0, *)) {
        if (g_watch) return;
        // Just before Core Animation shows what changed, which it does with 2000000.
        g_watch = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting | kCFRunLoopExit, true, 1999000, ^(CFRunLoopObserverRef o, CFRunLoopActivity a) {
            (void)a;
            NSArray<BloodcastRedSwitch *> *all = g_shown.allObjects;
            // macOS would lay out what just changed while it is being shown, which is too late to paint it.
            for (BloodcastRedSwitch *s in all) { [s layoutSubtreeIfNeeded]; [s paint]; }
            if (all.count) return;
            CFRunLoopObserverInvalidate(o);
            CFRelease(g_watch);
            g_watch = NULL;
        });
        CFRunLoopAddObserver(CFRunLoopGetMain(), g_watch, kCFRunLoopCommonModes);
    }
}
@end
