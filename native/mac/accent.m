// The color that things which are on, chosen or waiting have. A user who chose one in System Settings gets that. For everyone
// else macOS takes the one that Info.plist names, which is Bloodcast's red in assets/Assets.car. Every control of macOS goes
// by it on its own, also while it is shown. Here is what else has to know.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

// The color as 0xRRGGBB, or 0 while it is Bloodcast's own.
uint64_t bloodcast_desktop_colors(void) {
    static bool known;
    static uint64_t is;
    static id told;
    if (!told) told = [NSNotificationCenter.defaultCenter addObserverForName:NSSystemColorsDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        (void)n;
        known = false;
        bloodcast_wake_loop();
    }];
    if (known) return is;
    known = true;
    NSColor *now = [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace], *own = [[NSColor colorNamed:@"AccentColor"] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    uint64_t rgb[2] = { 0, 0 };
    NSColor *const both[] = { now, own };
    for (int i = 0; i < 2; i++) if (both[i]) rgb[i] = (uint64_t)lround(both[i].redComponent * 255) << 16 | (uint64_t)lround(both[i].greenComponent * 255) << 8 | (uint64_t)lround(both[i].blueComponent * 255);
    // Without the app around it, as in a check, there is no color of its own to tell it from.
    return is = own && rgb[0] != rgb[1] ? rgb[0] : 0;
}

@implementation BloodcastTile {
    NSImageView *_sign;
    CAGradientLayer *_face;
}
+ (instancetype)with:(NSString *)symbol side:(CGFloat)side corner:(CGFloat)corner {
    BloodcastTile *t = [self new];
    t.wantsLayer = YES;
    t.translatesAutoresizingMaskIntoConstraints = NO;
    t->_face = [CAGradientLayer layer];
    t->_face.frame = CGRectMake(0, 0, side, side);
    t->_face.cornerRadius = corner, t->_face.cornerCurve = kCACornerCurveContinuous;
    [t.layer addSublayer:t->_face];
    NSImageView *i = t->_sign = [NSImageView new];
    i.translatesAutoresizingMaskIntoConstraints = NO;
    i.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:side / 2 weight:NSFontWeightSemibold];
    i.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    // The name beside it says all there is to say, and macOS would read the sign for Files as "move".
    i.accessibilityElement = i.cell.accessibilityElement = NO;
    [t addSubview:i];
    [NSLayoutConstraint activateConstraints:@[
        [t.widthAnchor constraintEqualToConstant:side], [t.heightAnchor constraintEqualToConstant:side],
        [i.centerXAnchor constraintEqualToAnchor:t.centerXAnchor], [i.centerYAnchor constraintEqualToAnchor:t.centerYAnchor],
    ]];
    return t;
}
- (void)setChosen:(BOOL)chosen { if (_chosen != chosen) { _chosen = chosen; self.needsDisplay = YES; } }
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    if (!self.window) return;
    for (NSNotificationName n in @[NSWindowDidBecomeKeyNotification, NSWindowDidResignKeyNotification]) [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(turned:) name:n object:self.window];
}
- (void)turned:(NSNotification *)n { (void)n; self.needsDisplay = YES; }
- (BOOL)wantsUpdateLayer { return YES; }
// macOS asks for this again when the user picks another color, or light or dark.
- (void)updateLayer {
    const BOOL dark = [[self.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua], more = bloodcast_more_contrast();
    // In a window behind another one nothing has a color.
    const BOOL lit = self.chosen && self.window.isKeyWindow;
    NSColor *top, *low, *ink;
    if (lit) {
        low = [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        top = [low blendedColorWithFraction:0.22 ofColor:NSColor.whiteColor];
        // White can't be read on yellow.
        ink = low.redComponent * 3 + low.greenComponent * 6 + low.blueComponent > 6.27 ? [NSColor colorWithWhite:0.08 alpha:1] : NSColor.whiteColor;
    } else {
        const CGFloat white = dark ? 1 : 0;
        top = [NSColor colorWithWhite:white alpha:dark ? 0.17 : 0.07];
        low = [NSColor colorWithWhite:white alpha:dark ? 0.09 : 0.1];
        ink = [NSColor colorWithWhite:white alpha:more ? 1 : self.chosen ? 0.9 : dark ? 0.78 : 0.65];
    }
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.2];
    [CATransaction setDisableActions:bloodcast_less_motion() || !_face.colors];
    _face.colors = @[(id)low.CGColor, (id)top.CGColor];
    _face.borderWidth = more ? 1 : 0.5;
    _face.borderColor = [NSColor colorWithWhite:dark ? 1 : 0 alpha:more ? 0.8 : lit ? 0 : dark ? 0.1 : 0.05].CGColor;
    [CATransaction commit];
    _sign.contentTintColor = ink;
}
@end
