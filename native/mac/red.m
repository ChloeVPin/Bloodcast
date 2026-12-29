// The switch of macOS in the red of Bloodcast. macOS has no color for a switch, so this one is painted over as macOS lays it,
// before it is shown. All else is the system's own: how it slides, the glass under the finger, keyboard and VoiceOver.
#import "shared.h"
#import <CoreImage/CoreImage.h>
#import <QuartzCore/QuartzCore.h>

// INK_BRAND in art.blood.
static const CGFloat kRed[] = { 200 / 255.0, 21 / 255.0, 47 / 255.0 };
static NSHashTable<BloodcastRedSwitch *> *g_shown;
static CFRunLoopObserverRef g_watch;

// Whether `c` is the color of a switch that is on, and not our red yet. What is off, or in a window behind, is a faint white or black.
static bool is_lit(CGColorRef c, bool rail, CGFloat *alpha) {
    NSColor *n = c ? [[NSColor colorWithCGColor:c] colorUsingColorSpace:NSColorSpace.sRGBColorSpace] : nil;
    if (!n) return false;
    CGFloat r, g, b;
    [n getRed:&r green:&g blue:&b alpha:alpha];
    if (fabs(r - kRed[0]) + fabs(g - kRed[1]) + fabs(b - kRed[2]) < 0.02) return false;
    // The gray that one can choose as the color of the whole Mac is told by how much it covers.
    return MAX(r, MAX(g, b)) - MIN(r, MIN(g, b)) > 0.05 || (rail && *alpha > 0.4);
}

static void redden(CALayer *over) {
    for (CALayer *l in over.sublayers) {
        CGFloat alpha = 0;
        // The knob is not as long as the rail for its height.
        if (is_lit(l.backgroundColor, l.bounds.size.width > 1.8 * l.bounds.size.height, &alpha)) {
            CGColorRef red = CGColorCreateSRGB(kRed[0], kRed[1], kRed[2], alpha);
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            l.backgroundColor = red;
            [CATransaction commit];
            CGColorRelease(red);
        }
        redden(l);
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
    if (@available(macOS 26.0, *)) redden(self.layer);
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
