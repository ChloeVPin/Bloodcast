// The settings window: laid out as System Settings is, on the palette's glass, with the controls macOS has for it:
// a sidebar, grouped rows, a table, switches, pop-up buttons and search fields. `form` in settings.blood says what it shows, line by line, and this file
// only shows it. What the user does is queued as a key and a value until `bloodcast_form_event` asks for it.
#import "shared.h"

typedef NS_ENUM(NSInteger, Face) { FaceCard, FacePane, FacePill, FaceKey };
@interface BloodcastCard : NSView
// Whether it is white all the way, because something around it makes it thin.
@property(nonatomic) BOOL solid;
@property(nonatomic) Face face;
@property(nonatomic) BOOL lit;
+ (instancetype)with:(Face)face;
@end

// Holds what scrolls, and lets it fade out before the header and the bottom edge.
@interface BloodcastFade : NSView
@end

// A button that shows one of several choices. AppKit draws it; the menu is Bloodcast's own.
@interface BloodcastPopup : NSPopUpButton
@end
#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const CGFloat kSide = 212, kEdge = 8, kMargin = 24, kInset = 16, kWidest = 620, kTop = 52, kRoom = 132, kWays = 94, kRowH = 32;

@class BloodcastSettings;
static BloodcastSettings *g_settings;
static void forget_shown(void);

static NSMutableArray<NSString *> *g_events;
static void tell(NSString *key, NSString *value) {
    // A file dialog can outlast the window.
    if (!g_settings) return;
    // The control shows what the user did already. If Bloodcast decides otherwise it has to be put back, even
    // when `form` says the same as before.
    forget_shown();
    if (!g_events) g_events = [NSMutableArray array];
    [g_events addObject:[NSString stringWithFormat:@"%@\t%@", key, [value stringByReplacingOccurrencesOfString:@"\t" withString:@" "]]];
    bloodcast_wake_loop();
}

static NSString *field(NSArray<NSString *> *line, NSUInteger i) { return i < line.count ? line[i] : @""; }

// Where words begin. AppKit takes the side of macOS for what has no side of its own.
static NSTextAlignment near_side(void) { return bloodcast_from_right() ? NSTextAlignmentRight : NSTextAlignmentLeft; }

static NSTextField *label(NSString *text, CGFloat size, int role, NSColor *color) {
    NSTextField *t = [NSTextField labelWithString:text];
    t.alignment = near_side();
    t.font = bloodcast_font(size, role);
    t.textColor = color;
    t.translatesAutoresizingMaskIntoConstraints = NO;
    t.lineBreakMode = NSLineBreakByTruncatingTail;
    [t setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    return t;
}

// Text that breaks into as many lines as it needs.
static NSTextField *paragraph(NSString *text, CGFloat size, NSColor *color) {
    NSTextField *t = label(text, size, size < 13 ? TYPE_NOTE : TYPE_TEXT, color);
    t.lineBreakMode = NSLineBreakByWordWrapping;
    t.maximumNumberOfLines = 0;
    t.cell.wraps = YES;
    return t;
}

static BOOL plain_glass(void) {
    NSWorkspace *w = NSWorkspace.sharedWorkspace;
    return w.accessibilityDisplayShouldIncreaseContrast || w.accessibilityDisplayShouldReduceTransparency;
}
static BOOL still(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }
static BOOL is_dark(NSAppearance *a) { return [[a bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua]; }

static BOOL is_plain(unichar c) { return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'); }

static void announce(NSWindow *w, NSString *text) {
    NSAccessibilityPostNotificationWithUserInfo(w, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: text, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
}

// Shows which control has the keyboard, in place of macOS's blue ring: a field gets a soft edge of its own shape, and
// anything else a quiet outline, but only once Tab went there.
@interface BloodcastHalo : NSView
@property(nonatomic) CGFloat radius;
@property(nonatomic) BOOL soft;
@end
@implementation BloodcastHalo
- (BOOL)wantsUpdateLayer { return YES; }
- (NSView *)hitTest:(NSPoint)p { (void)p; return nil; }
- (BOOL)isAccessibilityElement { return NO; }
- (void)updateLayer {
    BOOL dark = is_dark(self.effectiveAppearance), more = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast;
    NSColor *(^tone)(CGFloat) = ^(CGFloat a) { return [NSColor colorWithWhite:dark ? 1 : 0 alpha:a]; };
    self.layer.backgroundColor = self.soft && dark ? tone(0.05).CGColor : nil;
    self.layer.borderColor = tone(more ? 1 : self.soft ? 0.22 : 0.45).CGColor;
    self.layer.borderWidth = more ? 2 : self.soft ? 1 : 2;
    self.layer.cornerRadius = MIN(self.radius, self.bounds.size.height / 2);
}
@end

// A shortcut that is recorded anew by a click. While it records, every key is its own and not the menus'.
@interface BloodcastKeys : NSButton
@property(nonatomic, copy) NSString *target_, *caps;
@property(nonatomic) BOOL recording;
// What Tab does while it records.
@property(nonatomic, copy) void (^tab)(void);
@end
// The space bar is the only key whose name is a word.
static NSString *cap_word(NSString *cap) { return [cap isEqualToString:@"Space"] ? W(@"Space") : cap; }

// `caps` with their names, as they are read.
static NSString *said_caps(NSString *caps) {
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    for (NSString *cap in [caps componentsSeparatedByString:@" "]) [all addObject:cap_word(cap)];
    return [all componentsJoinedByString:@" "];
}

@implementation BloodcastKeys
- (instancetype)initWithTarget:(NSString *)target {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    self.target_ = target;
    self.bezelStyle = NSBezelStylePush;
    self.focusRingType = NSFocusRingTypeNone;
    self.target = self;
    self.action = @selector(press:);
    self.translatesAutoresizingMaskIntoConstraints = NO;
    return self;
}
- (void)press:(id)sender {
    (void)sender;
    if (self.recording) tell(@"stop", @""); else tell([@"record:" stringByAppendingString:self.target_], @"");
}
- (void)show:(NSString *)caps recording:(BOOL)on name:(NSString *)name {
    self.caps = caps;
    BOOL was = self.recording;
    self.recording = on;
    BOOL empty = !on && !caps.length;
    self.bezelColor = on ? NSColor.controlAccentColor : nil;
    NSColor *ink = on ? NSColor.whiteColor : empty ? NSColor.secondaryLabelColor : NSColor.controlTextColor;
    self.attributedTitle = [[NSAttributedString alloc] initWithString:on ? W(@"Type a Shortcut") : empty ? W(@"Record") : said_caps(caps)
        attributes:@{NSForegroundColorAttributeName: ink, NSFontAttributeName: bloodcast_font(NSFont.systemFontSize, empty || on ? TYPE_TEXT : TYPE_KEY)}];
    self.accessibilityLabel = [W(@"Shortcut for {1}") stringByReplacingOccurrencesOfString:@"{1}" withString:name ?: @""];
    self.accessibilityValue = on ? W(@"Recording, type a shortcut") : empty ? W(@"None") : said_caps(caps);
    if (on && !was) [self.window makeFirstResponder:self];
}
- (BOOL)acceptsFirstResponder { return self.recording || super.acceptsFirstResponder; }
- (BOOL)resignFirstResponder {
    if (self.recording) tell(@"stop", @"");
    return [super resignFirstResponder];
}
- (void)take:(NSEvent *)e {
    NSEventModifierFlags f = e.modifierFlags;
    // Tab goes on to the alias.
    if (e.keyCode == 48 && self.tab && !(f & (NSEventModifierFlagCommand | NSEventModifierFlagOption | NSEventModifierFlagControl))) { self.tab(); return; }
    int mods = (f & NSEventModifierFlagCommand ? 1 : 0) | (f & NSEventModifierFlagShift ? 2 : 0) | (f & NSEventModifierFlagOption ? 4 : 0) | (f & NSEventModifierFlagControl ? 8 : 0);
    NSString *base = [e charactersByApplyingModifiers:0].lowercaseString;
    if (!base.length) base = e.charactersIgnoringModifiers.lowercaseString;
    unichar ch = base.length ? [base characterAtIndex:0] : 0;
    // A Cyrillic or Greek layout types Latin letters with Command, and a French one digits with Shift.
    if (ch > 32 && ch != 127 && !(ch >= 0xF700 && ch <= 0xF8FF) && !is_plain(ch)) {
        NSEventModifierFlags with[] = {NSEventModifierFlagCommand, NSEventModifierFlagShift};
        for (int i = 0; i < 2; i++) {
            NSString *other = [e charactersByApplyingModifiers:with[i]].lowercaseString;
            if (other.length == 1 && is_plain([other characterAtIndex:0])) { ch = [other characterAtIndex:0]; break; }
        }
    }
    if (ch == 27) tell(@"stop", @"");
    else if (ch == 127 && mods == 0 && self.target_.length) tell(@"clear_keys", @"");
    else tell(@"chord", [NSString stringWithFormat:@"%d %d", mods, ch]);
}
- (void)keyDown:(NSEvent *)e {
    if (!self.recording) { [super keyDown:e]; return; }
    if (!e.isARepeat) [self take:e];
}
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    if (!self.recording || e.type != NSEventTypeKeyDown) return [super performKeyEquivalent:e];
    if (!e.isARepeat) [self take:e];
    return YES;
}
@end

// A surface on the glass: a card of rows, the pane of the sidebar, the pill of the chosen page, a key.
@implementation BloodcastCard
+ (instancetype)with:(Face)face {
    BloodcastCard *c = [self new];
    c.wantsLayer = YES;
    c.face = face;
    c.translatesAutoresizingMaskIntoConstraints = NO;
    return c;
}
- (void)setLit:(BOOL)lit { if (_lit != lit) { _lit = lit; self.needsDisplay = YES; } }
- (void)setFrameSize:(NSSize)size { [super setFrameSize:size]; self.needsDisplay = YES; }
- (BOOL)wantsUpdateLayer { return YES; }
- (NSView *)hitTest:(NSPoint)p { return self.face == FaceCard || self.face == FacePane ? [super hitTest:p] : nil; }
- (void)updateLayer {
    BOOL dark = is_dark(self.effectiveAppearance), more = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast;
    CGFloat fill = 0;
    switch (self.face) {
        case FaceCard: fill = dark ? 0.065 : 0.55; break;
        case FacePane: fill = dark ? 0.045 : 0.35; break;
        case FacePill: fill = (dark ? 0.11 : 0.08) * (self.lit ? 1.7 : 1); break;
        case FaceKey: fill = dark ? 0.13 : 0.75; break;
    }
    // White on the dark glass. On the light one cards and keys are lighter than it too, and only marks are dark.
    BOOL white = dark || self.face != FacePill, round = self.face == FacePill || self.face == FaceKey;
    self.layer.backgroundColor = [NSColor colorWithWhite:white ? 1 : 0 alpha:self.solid ? 1 : fill].CGColor;
    self.layer.cornerRadius = !round ? 18 : MIN(self.bounds.size.width, self.bounds.size.height) / 2;
    self.layer.cornerCurve = !round ? kCACornerCurveContinuous : kCACornerCurveCircular;
    self.layer.borderWidth = more ? 1 : self.face == FacePill || self.solid ? 0 : 0.5;
    self.layer.borderColor = more ? NSColor.labelColor.CGColor : [NSColor colorWithWhite:dark ? 1 : 0 alpha:dark ? 0.09 : 0.06].CGColor;
}
@end

// What lies between the glass and the page, so that words can be read over anything. Like the palette's it is thinner
// at the bottom, and it is all there is when the user wants no glass.
@interface BloodcastShade : NSView
@property(nonatomic) CAGradientLayer *paint;
// How much of it is the palette's own shade, from 0 to 1, while one window turns into the other.
@property(nonatomic) CGFloat night;
@end
@implementation BloodcastShade
- (void)setNight:(CGFloat)night { _night = night; self.needsLayout = YES; }
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; self.needsLayout = YES; }
- (void)layout {
    [super layout];
    if (!self.paint) {
        self.paint = [CAGradientLayer layer];
        self.paint.endPoint = CGPointMake(0.5, 0.0);
        [self.layer addSublayer:self.paint];
    }
    BOOL dark = is_dark(self.effectiveAppearance), whole = plain_glass();
    NSMutableArray *colors = [NSMutableArray array];
    for (int i = 0; i <= 10; i++) {
        CGFloat at = i / 10.0, gone = whole ? 0 : at * at * (3 - 2 * at);
        // The same glass as the palette's, with more shade for its many small words.
        CGFloat shade = bloodcast_shade(!dark), alpha = whole ? 1 : dark ? MIN(0.92, shade + 0.26) : MIN(0.94, shade + 0.16) * (1 - 0.15 * gone);
        CGFloat n = self.night, was = whole ? 1 : dark ? shade : shade * (1 - 0.3 * gone);
        [colors addObject:(id)[NSColor colorWithSRGBRed:(dark ? 0.024 : 0.955) * (1 - n) + (dark ? 0.055 : 0.972) * n green:(dark ? 0.020 : 0.955) * (1 - n) + (dark ? 0.055 : 0.968) * n blue:(dark ? 0.024 : 0.965) * (1 - n) + (dark ? 0.063 : 0.972) * n alpha:alpha * (1 - n) + was * n].CGColor];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.paint.startPoint = CGPointMake(0.5, 0.6 * (1 - self.night) + 200 / MAX(200, self.bounds.size.height) * self.night);
    self.paint.colors = colors;
    self.paint.frame = self.bounds;
    [CATransaction commit];
}
@end

// Holds what scrolls, and lets it fade out before the header and the bottom edge.
@implementation BloodcastFade
- (void)layout {
    [super layout];
    CGFloat h = self.bounds.size.height;
    if (h < 1) return;
    CAGradientLayer *m = (CAGradientLayer *)self.layer.mask ?: [CAGradientLayer layer];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    id on = (id)NSColor.blackColor.CGColor, off = (id)NSColor.clearColor.CGColor;
    m.colors = @[off, on, on, off];
    m.startPoint = CGPointMake(0.5, 0);
    m.endPoint = CGPointMake(0.5, 1);
    m.locations = @[@(2 / h), @(26 / h), @(1 - (kTop + 2) / h), @(1 - (kTop - 16) / h)];
    m.frame = self.bounds;
    self.layer.mask = m;
    [CATransaction commit];
}
@end

// Goes from 0 to 1 and back as if on a spring, from wherever it is, so that what grows can turn around half way.
@interface BloodcastSpring : NSObject
@property(nonatomic) CGFloat grown, speed, goal;
@property(nonatomic) CADisplayLink *beat;
@property(nonatomic) CFTimeInterval last;
@property(nonatomic, weak) NSView *view;
@property(nonatomic, copy) void (^draw)(void), (^done)(void);
@end
@implementation BloodcastSpring
+ (instancetype)on:(NSView *)v draw:(void (^)(void))draw done:(void (^)(void))done {
    BloodcastSpring *s = [self new];
    s.view = v;
    s.draw = draw;
    s.done = done;
    return s;
}
- (void)go:(CGFloat)goal {
    self.goal = goal;
    if (still()) { self.grown = goal; [self stop]; self.draw(); self.done(); return; }
    if (self.beat) return;
    self.last = 0;
    self.beat = [self.view displayLinkWithTarget:self selector:@selector(step:)];
    [self.beat addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)step:(CADisplayLink *)l {
    CGFloat dt = self.last ? MIN(0.05, l.timestamp - self.last) : 1 / 60.0;
    self.last = l.timestamp;
    CGFloat stiff = self.goal > 0 ? 420 : 620, damp = self.goal > 0 ? 32 : 46;
    for (int i = 0; i < 8; i++) {
        self.speed += (stiff * (self.goal - self.grown) - damp * self.speed) * dt / 8;
        self.grown += self.speed * dt / 8;
    }
    BOOL there = fabs(self.goal - self.grown) < 0.004 && fabs(self.speed) < 0.05;
    if (there) { self.grown = self.goal; [self stop]; }
    self.draw();
    if (there) self.done();
}
- (void)stop {
    self.speed = 0;
    [self.beat invalidate];
    self.beat = nil;
}
@end

static CGFloat ramp(CGFloat at, CGFloat from, CGFloat to) { CGFloat t = MAX(0, MIN(1, (at - from) / (to - from))); return t * t * (3 - 2 * t); }

// The shortcut that opens Bloodcast, as large keys of glass. To record another, the keys run together into one, which
// parts into the new ones.
@interface BloodcastLargeKeys : BloodcastKeys
// Wider than any of it, in the middle, so that nothing moves with the width of the button.
@property(nonatomic) NSView *stage, *glass;
@property(nonatomic) NSLayoutConstraint *wide;
@property(nonatomic) NSMutableArray<NSView *> *faces;
@property(nonatomic) NSArray<NSTextField *> *words, *old;
@property(nonatomic) NSArray<NSNumber *> *old_alpha;
@property(nonatomic) NSArray<NSValue *> *from, *to;
@property(nonatomic) BloodcastSpring *spring;
@property(nonatomic, copy) NSString *drawn;
@end
static const CGFloat kKey = 60, kKeyGap = 12, kStage = 640;
@implementation BloodcastLargeKeys
- (instancetype)initWithTarget:(NSString *)target {
    if (!(self = [super initWithTarget:target])) return nil;
    self.bordered = NO;
    self.title = @"";
    self.clipsToBounds = NO;
    self.faces = [NSMutableArray array];
    self.stage = [NSView new];
    self.glass = [NSView new];
    NSView *under = self.glass;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) if (!plain_glass()) {
        // Glass in here flows together where it is closer than this. The keys at rest are not.
        NSGlassEffectContainerView *c = [NSGlassEffectContainerView new];
        c.spacing = 9;
        c.contentView = self.glass;
        under = c;
    }
#endif
    under.frame = self.stage.bounds;
    under.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.stage addSubview:under];
    self.stage.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:self.stage];
    self.wide = [self.widthAnchor constraintEqualToConstant:kKey];
    [NSLayoutConstraint activateConstraints:@[
        self.wide, [self.heightAnchor constraintEqualToConstant:kKey],
        [self.stage.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [self.stage.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.stage.widthAnchor constraintEqualToConstant:kStage], [self.stage.heightAnchor constraintEqualToConstant:kKey],
    ]];
    __weak BloodcastLargeKeys *k = self;
    self.spring = [BloodcastSpring on:self draw:^{ [k draw_at:k.spring.grown]; } done:^{ [k settle]; }];
    return self;
}
- (NSSize)intrinsicContentSize { return NSMakeSize(NSViewNoIntrinsicMetric, NSViewNoIntrinsicMetric); }
- (NSView *)hitTest:(NSPoint)p { return NSPointInRect([self convertPoint:p fromView:self.superview], self.bounds) ? self : nil; }
- (void)drawRect:(NSRect)r { (void)r; }
- (NSView *)face {
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) if (!plain_glass()) {
        NSGlassEffectView *g = [NSGlassEffectView new];
        g.style = NSGlassEffectViewStyleRegular;
        g.cornerRadius = kKey / 2;
        return g;
    }
#endif
    BloodcastCard *c = [BloodcastCard with:FaceKey];
    c.translatesAutoresizingMaskIntoConstraints = YES;
    c.solid = !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast;
    return c;
}
// Plain keys are solid, and thin only all together, so that none shows through another while they run together.
- (void)thin {
    BloodcastCard *c = (BloodcastCard *)self.faces.firstObject;
    if ([c isKindOfClass:BloodcastCard.class] && c.solid) self.glass.alphaValue = is_dark(self.effectiveAppearance) ? 0.13 : 0.75;
}
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; [self thin]; }
- (void)draw_at:(CGFloat)g {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    NSUInteger n = self.from.count, m = self.to.count;
    for (NSUInteger i = 0; i < self.faces.count; i++) {
        NSRect a = self.from[MIN(i, n - 1)].rectValue, b = self.to[MIN(i, m - 1)].rectValue;
        self.faces[i].frame = NSMakeRect(a.origin.x + (b.origin.x - a.origin.x) * g, 0, a.size.width + (b.size.width - a.size.width) * g, kKey);
    }
    for (NSUInteger i = 0; i < self.old.count; i++) self.old[i].alphaValue = self.old_alpha[i].doubleValue * (1 - ramp(g, 0, 0.4));
    for (NSView *w in self.words) w.alphaValue = ramp(g, 0.45, 0.95);
    [CATransaction commit];
}
// What lies inside another by now can go without a change on screen.
- (void)settle {
    while (self.faces.count > self.to.count) { [self.faces.lastObject removeFromSuperview]; [self.faces removeLastObject]; }
    for (NSView *v in self.old) [v removeFromSuperview];
    self.old = nil;
}
- (void)viewDidMoveToWindow { [super viewDidMoveToWindow]; if (!self.window && self.spring.beat) { [self.spring stop]; [self draw_at:1]; [self settle]; } }
- (void)show:(NSString *)caps recording:(BOOL)on name:(NSString *)name {
    [super show:caps recording:on name:name];
    self.attributedTitle = [[NSAttributedString alloc] initWithString:@""];
    self.bezelColor = nil;
    NSString *want = on ? @"" : caps;
    NSString *said = said_caps(want);
    if (self.drawn && [said isEqualToString:self.drawn]) return;
    BOOL first = !self.drawn;
    self.drawn = said;
    // It goes on from where it is, also in the middle of the last change.
    NSMutableArray *old = [NSMutableArray array], *seen = [NSMutableArray array], *at = [NSMutableArray array];
    for (NSView *v in [self.old ?: @[] arrayByAddingObjectsFromArray:self.words ?: @[]]) { [old addObject:v]; [seen addObject:@(v.alphaValue)]; }
    for (NSView *v in self.faces) [at addObject:[NSValue valueWithRect:v.frame]];
    self.old = old;
    self.old_alpha = seen;
    NSMutableArray *words = [NSMutableArray array], *to = [NSMutableArray array];
    CGFloat all = -kKeyGap;
    for (NSString *cap in want.length ? [want componentsSeparatedByString:@" "] : @[on ? W(@"Press the new keys") : W(@"Record")]) {
        BOOL one = cap.length < 2;
        NSTextField *t = label(cap_word(cap), one ? 26 : 17, TYPE_KEY, NSColor.labelColor);
        t.translatesAutoresizingMaskIntoConstraints = YES;
        [t sizeToFit];
        CGFloat w = one ? kKey : ceil(t.frame.size.width) + 72;
        [to addObject:[NSValue valueWithRect:NSMakeRect(all + kKeyGap, 0, w, kKey)]];
        all += kKeyGap + w;
        [words addObject:t];
        [self.stage addSubview:t];
    }
    for (NSUInteger i = 0; i < to.count; i++) {
        NSRect r = NSOffsetRect([to[i] rectValue], round((kStage - all) / 2), 0);
        to[i] = [NSValue valueWithRect:r];
        NSSize s = [words[i] frame].size;
        [words[i] setFrameOrigin:NSMakePoint(round(NSMidX(r) - s.width / 2), round((kKey - s.height) / 2))];
    }
    self.words = words;
    self.to = to;
    self.from = first ? to : at;
    while (self.faces.count < MAX(self.to.count, self.from.count)) { NSView *f = [self face]; [self.glass addSubview:f]; [self.faces addObject:f]; }
    self.wide.constant = all;
    [self.spring stop];
    self.spring.grown = 0;
    if (first) { [self thin]; [self draw_at:1]; [self settle]; return; }
    [self thin];
    [self draw_at:0];
    [self.spring go:1];
}
@end

// The round + at the end of a heading.
@interface BloodcastPlus : NSButton
@end
@implementation BloodcastPlus
@end

#pragma mark Glass

// Glass of the shape that is asked for, or its look before macOS 26 and for who wants no glass.
static NSView *glass_of(CGFloat radius) {
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) if (!plain_glass()) {
        NSGlassEffectView *g = [NSGlassEffectView new];
        g.style = NSGlassEffectViewStyleRegular;
        g.cornerRadius = radius;
        return g;
    }
#endif
    NSVisualEffectView *v = [NSVisualEffectView new];
    v.material = NSVisualEffectMaterialMenu;
    v.state = NSVisualEffectStateActive;
    v.wantsLayer = YES;
    v.layer.cornerRadius = radius;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.layer.masksToBounds = YES;
    v.layer.borderWidth = 0.5;
    v.layer.borderColor = [NSColor colorWithWhite:0.5 alpha:0.4].CGColor;
    return v;
}

// A field on glass. A click beside the words is one on the field.
@interface BloodcastWell : NSView
@property(nonatomic) NSTextField *field;
// Empties a search.
@property(nonatomic) NSButton *wipe;
@end
@implementation BloodcastWell
+ (instancetype)with:(NSTextField *)f high:(CGFloat)high {
    BloodcastWell *w = [self new];
    w.translatesAutoresizingMaskIntoConstraints = NO;
    w.field = f;
    f.alignment = near_side();
    f.font = bloodcast_font(13, TYPE_TEXT);
    f.bezeled = f.bordered = NO;
    f.drawsBackground = NO;
    f.backgroundColor = NSColor.clearColor;
    f.focusRingType = NSFocusRingTypeNone;
    f.translatesAutoresizingMaskIntoConstraints = NO;
    NSView *g = glass_of(high / 2);
    g.translatesAutoresizingMaskIntoConstraints = NO;
    [w addSubview:g];
    [w addSubview:f];
    [NSLayoutConstraint activateConstraints:@[
        [w.heightAnchor constraintEqualToConstant:high],
        [g.leadingAnchor constraintEqualToAnchor:w.leadingAnchor], [g.trailingAnchor constraintEqualToAnchor:w.trailingAnchor], [g.topAnchor constraintEqualToAnchor:w.topAnchor], [g.bottomAnchor constraintEqualToAnchor:w.bottomAnchor],
        [f.centerYAnchor constraintEqualToAnchor:w.centerYAnchor],
    ]];
    return w;
}
// A field to search in: a glass on the left, and what empties it on the right.
+ (instancetype)search:(NSTextField *)f {
    BloodcastWell *w = [self with:f high:30];
    f.accessibilitySubrole = NSAccessibilitySearchFieldSubrole;
    f.usesSingleLineMode = YES;
    f.cell.scrollable = YES;
    [f setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSImageView *mark = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:nil]];
    mark.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:12 weight:NSFontWeightMedium];
    mark.contentTintColor = NSColor.secondaryLabelColor;
    mark.accessibilityElement = NO;
    w.wipe = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"xmark.circle.fill" accessibilityDescription:nil] target:w action:@selector(empty:)];
    w.wipe.bordered = NO;
    w.wipe.focusRingType = NSFocusRingTypeNone;
    w.wipe.contentTintColor = NSColor.secondaryLabelColor;
    w.wipe.accessibilityLabel = W(@"Clear");
    w.wipe.hidden = YES;
    for (NSView *v in @[mark, w.wipe]) { v.translatesAutoresizingMaskIntoConstraints = NO; [w addSubview:v]; [v.centerYAnchor constraintEqualToAnchor:w.centerYAnchor].active = YES; }
    [NSLayoutConstraint activateConstraints:@[
        [mark.centerXAnchor constraintEqualToAnchor:w.leadingAnchor constant:16], [f.leadingAnchor constraintEqualToAnchor:w.leadingAnchor constant:26],
        [f.trailingAnchor constraintEqualToAnchor:w.trailingAnchor constant:-28], [w.wipe.centerXAnchor constraintEqualToAnchor:w.trailingAnchor constant:-16],
    ]];
    return w;
}
- (void)empty:(id)sender {
    (void)sender;
    self.field.stringValue = @"";
    [self typed];
    [self.field.delegate controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:self.field]];
    [self.window makeFirstResponder:self.field];
}
- (void)typed { self.wipe.hidden = !self.field.stringValue.length; }
- (void)mouseDown:(NSEvent *)e { (void)e; if (self.field.editable) [self.window makeFirstResponder:self.field]; }
@end

static void bend_glass(NSView *glass, CGFloat bend) {
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) if ([glass isKindOfClass:NSGlassEffectView.class]) ((NSGlassEffectView *)glass).cornerRadius = bend;
#endif
    if ([glass isKindOfClass:NSVisualEffectView.class]) glass.layer.cornerRadius = bend;
}

#pragma mark Menus

static const CGFloat kLine = 28, kPad = 6, kBend = 20, kAir = 40;
// No menu is larger than this, nor than the screen. What it has no room for scrolls, and half a line at the end says so.
static const CGFloat kTallest = 356, kMenuWidest = 320, kButtonWidest = 300;
// Where words start in a line of the menu and in a closed button, and how round that is.
static const CGFloat kWords = 32, kFirst = 12, kFace = 6;

// Holds what is in the menu upside up.
@interface BloodcastSheet : NSView
@end
@implementation BloodcastSheet
- (BOOL)isFlipped { return YES; }
@end

@interface BloodcastLine : NSView
@property(nonatomic, copy) void (^take)(void);
@end
@implementation BloodcastLine
- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityMenuItemRole; }
- (BOOL)accessibilityPerformPress { self.take(); return YES; }
@end

// Where a menu with `whole` in it opens from a button `at`, inside `room`. The top right corner stays, and all else opens away
// from it: up when there is no room below, and to the right when there is none on the left. From right to left it is the top
// left one.
static NSRect menu_place(NSRect at, NSSize whole, NSRect room, bool from_right) {
    room = NSInsetRect(room, 8, 8);
    CGFloat wide = MIN(MIN(whole.width, kMenuWidest), room.size.width), high = MIN(MIN(whole.height, kTallest), room.size.height);
    BOOL up = NSMaxY(at) + 4 - high < NSMinY(room), right = from_right ? NSMinX(at) - 4 + wide <= NSMaxX(room) : NSMaxX(at) + 4 - wide < NSMinX(room);
    CGFloat x = right ? NSMinX(at) - 4 : NSMaxX(at) + 4 - wide, y = up ? NSMinY(at) - 4 : NSMaxY(at) + 4 - high;
    return NSMakeRect(MAX(NSMinX(room), MIN(x, NSMaxX(room) - wide)), MAX(NSMinY(room), MIN(y, NSMaxY(room) - high)), wide, high);
}

@class BloodcastPopup;
// The open menu of a popup button. The button itself turns into it: its shape stretches into the menu's glass while the
// choice it shows goes to its place among the others, and all that goes back again. The button is hidden meanwhile, so
// that there is only ever one of the two. The keyboard stays in the window below.
@interface BloodcastMenu : NSObject
@property(nonatomic, weak) BloodcastPopup *owner;
@property(nonatomic) NSPanel *panel;
@property(nonatomic) NSView *glass, *clip, *sheet, *face;
@property(nonatomic) NSImageView *arrows, *mark;
@property(nonatomic) BloodcastCard *lit;
// How much of the list is above the menu, and what shows where that is.
@property(nonatomic) CGFloat above, tall;
@property(nonatomic) NSView *thumb;
@property(nonatomic) NSTimer *pull;
@property(nonatomic) NSMutableArray<BloodcastLine *> *lines;
@property(nonatomic) NSInteger sel;
@property(nonatomic) NSRect from, to;
@property(nonatomic) BloodcastSpring *spring;
@property(nonatomic) BOOL open, went;
// Where the menu was opened from and where the pointer is, on the screen.
@property(nonatomic) NSPoint pressed, at;
@property(nonatomic) id watch;
@end
static BloodcastMenu *g_menu;

// Where on the screen an event of the mouse was. The pointer may be elsewhere by now, or never have been there: other apps can click too.
static NSPoint place_of(NSEvent *e) { return e.window ? [e.window convertPointToScreen:e.locationInWindow] : e.locationInWindow; }

@implementation BloodcastMenu
- (void)open:(BloodcastPopup *)b {
    self.owner = b;
    self.sel = b.indexOfSelectedItem;
    self.lines = [NSMutableArray array];
    NSWindow *w = b.window;
    NSRect at = [w convertRectToScreen:[b convertRect:b.bounds toView:nil]];
    CGFloat wide = at.size.width + 8;
    for (NSMenuItem *i in b.itemArray) wide = MAX(wide, ceil([i.title sizeWithAttributes:@{NSFontAttributeName: bloodcast_font(13, TYPE_TEXT)}].width) + 2 * kPad + 48);
    self.tall = b.numberOfItems * kLine + 2 * kPad;
    self.to = menu_place(at, NSMakeSize(wide, self.tall), (w.screen ?: NSScreen.mainScreen).visibleFrame, bloodcast_from_right());
    wide = self.to.size.width;
    // The choice there is starts in the middle.
    [self pull_to:kPad + (MAX(0, self.sel) + 0.5) * kLine - self.to.size.height / 2];
    self.from = at;
    NSRect all = NSInsetRect(NSUnionRect(self.from, self.to), -kAir, -kAir);
    self.panel = [[NSPanel alloc] initWithContentRect:all styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    self.panel.releasedWhenClosed = NO;
    self.panel.opaque = NO;
    self.panel.backgroundColor = NSColor.clearColor;
    self.panel.hasShadow = NO;
    self.panel.becomesKeyOnlyIfNeeded = YES;
    self.panel.appearance = w.effectiveAppearance;
    self.to = NSOffsetRect(self.to, -all.origin.x, -all.origin.y);
    NSView *root = self.panel.contentView;
    root.wantsLayer = YES;
    self.glass = glass_of(kFace);
    [root addSubview:self.glass];
    // What the button is made of, which turns into glass.
    self.face = [NSView new];
    self.face.wantsLayer = YES;
    self.face.layer.cornerCurve = kCACornerCurveContinuous;
    self.face.layer.backgroundColor = (is_dark(w.effectiveAppearance) ? [NSColor colorWithWhite:1 alpha:0.1] : [NSColor colorWithWhite:0 alpha:0.08]).CGColor;
    [root addSubview:self.face];
    self.clip = [NSView new];
    self.clip.wantsLayer = YES;
    self.clip.layer.masksToBounds = YES;
    self.clip.layer.cornerCurve = kCACornerCurveContinuous;
    [root addSubview:self.clip];
    self.sheet = [BloodcastSheet new];
    self.sheet.wantsLayer = YES;
    self.sheet.accessibilityRole = NSAccessibilityMenuRole;
    self.sheet.accessibilityLabel = b.accessibilityLabel;
    self.sheet.accessibilityElement = YES;
    self.sheet.accessibilityParent = b;
    [self.clip addSubview:self.sheet];
    self.arrows = [NSImageView imageViewWithImage:[[NSImage imageWithSystemSymbolName:@"chevron.up.chevron.down" accessibilityDescription:nil] imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:10 weight:NSFontWeightSemibold]]];
    self.arrows.imageScaling = NSImageScaleNone;
    self.arrows.contentTintColor = NSColor.labelColor;
    self.arrows.accessibilityElement = NO;
    [root addSubview:self.arrows];
    self.lit = [BloodcastCard with:FacePill];
    self.lit.translatesAutoresizingMaskIntoConstraints = YES;
    self.lit.lit = YES;
    [self.sheet addSubview:self.lit];
    for (NSInteger i = 0; i < b.numberOfItems; i++) {
        BloodcastLine *l = [[BloodcastLine alloc] initWithFrame:NSMakeRect(kPad, kPad + i * kLine, wide - 2 * kPad, kLine)];
        l.accessibilityLabel = [b itemTitleAtIndex:i];
        l.accessibilityParent = self.sheet;
        __weak BloodcastMenu *me = self;
        l.take = ^{ [me take:i]; };
        NSTextField *t = label([b itemTitleAtIndex:i], 13, TYPE_TEXT, NSColor.labelColor);
        t.translatesAutoresizingMaskIntoConstraints = YES;
        [t sizeToFit];
        [t setFrameSize:NSMakeSize(MIN(t.frame.size.width, l.frame.size.width - kWords - 6), t.frame.size.height)];
        t.accessibilityElement = NO;
        [t setFrameOrigin:NSMakePoint(bloodcast_from_right() ? l.frame.size.width - kWords + 2 - t.frame.size.width : kWords - 2, round((kLine - t.frame.size.height) / 2))];
        [l addSubview:t];
        if (i == b.indexOfSelectedItem) {
            l.accessibilitySelected = YES;
            NSImageView *mark = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"checkmark" accessibilityDescription:nil]];
            mark.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightSemibold];
            mark.contentTintColor = NSColor.labelColor;
            mark.frame = NSMakeRect(bloodcast_from_right() ? l.frame.size.width - 25 : 9, 6, 16, 16);
            mark.accessibilityElement = NO;
            [l addSubview:mark];
            self.mark = mark;
        }
        [self.sheet addSubview:l];
        [self.lines addObject:l];
    }
    self.thumb = [NSView new];
    self.thumb.wantsLayer = YES;
    self.thumb.layer.cornerRadius = 1.5;
    self.thumb.layer.backgroundColor = (is_dark(w.effectiveAppearance) ? [NSColor colorWithWhite:1 alpha:0.35] : [NSColor colorWithWhite:0 alpha:0.3]).CGColor;
    self.thumb.hidden = self.tall <= self.to.size.height;
    [self.clip addSubview:self.thumb];
    [self light:self.sel jump:YES];
    [w addChildWindow:self.panel ordered:NSWindowAbove];
    self.open = YES;
    NSEvent *by = NSApp.currentEvent;
    self.pressed = self.at = by.type == NSEventTypeLeftMouseDown ? place_of(by) : NSEvent.mouseLocation;
    __weak BloodcastMenu *me = self;
    self.watch = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown | NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged | NSEventMaskMouseMoved | NSEventMaskScrollWheel handler:^NSEvent *(NSEvent *e) { return me ? [me see:e] : e; }];
    [self.sheet addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseMoved | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
    self.spring = [BloodcastSpring on:root draw:^{ [me draw]; } done:^{ if (!me.open) [me end]; }];
    [self draw];
    [self.spring go:1];
    NSAccessibilityPostNotification(self.sheet, NSAccessibilityCreatedNotification);
}
- (void)mouseMoved:(NSEvent *)e { self.at = place_of(e); [self point]; }
- (void)pull_to:(CGFloat)y { self.above = MAX(0, MIN(round(y), self.tall - self.to.size.height)); }
- (void)scroll_by:(CGFloat)y {
    CGFloat was = self.above;
    [self pull_to:was + y];
    if (self.above != was) [self draw];
}
// Lets it fade out where there is more, and says how far down it is.
- (void)edge:(CGFloat)shown {
    CGFloat h = self.clip.bounds.size.height, more = self.tall - self.to.size.height;
    if (more <= 0 || h < 1) return;
    CAGradientLayer *m = (CAGradientLayer *)self.clip.layer.mask ?: [CAGradientLayer layer];
    id on = (id)NSColor.blackColor.CGColor;
    // Over the first and the last lines that are out of sight it comes in little by little.
    id top = (id)[NSColor colorWithWhite:0 alpha:1 - shown * MIN(1, self.above / kLine)].CGColor, end = (id)[NSColor colorWithWhite:0 alpha:1 - shown * MIN(1, (more - self.above) / kLine)].CGColor;
    CGFloat part = MIN(0.5, 24 / h);
    m.colors = @[end, on, on, top];
    m.startPoint = CGPointMake(0.5, 0);
    m.endPoint = CGPointMake(0.5, 1);
    m.locations = @[@0, @(part), @(1 - part), @1];
    m.frame = self.clip.bounds;
    self.clip.layer.mask = m;
    CGFloat room = h - 2 * kFace - 12, high = MAX(24, room * self.to.size.height / self.tall);
    self.thumb.frame = NSMakeRect(bloodcast_from_right() ? 2 : self.clip.bounds.size.width - 5, h - kFace - 6 - high - (room - high) * self.above / more, 3, high);
    self.thumb.alphaValue = shown;
}

// How it looks when it has grown so far.
- (void)draw {
    BloodcastPopup *own = self.owner;
    // The page may have moved, and another choice may have another width.
    if (own.window && own.bounds.size.width > 1) self.from = [self.panel convertRectFromScreen:[own.window convertRectToScreen:[own convertRect:own.bounds toView:nil]]];
    CGFloat g = self.spring.grown, in = MAX(0, MIN(1, g)), rest = MAX(0, MIN(1, (in - 0.25) / 0.5)), turned = MIN(1, in / 0.35);
    NSRect a = self.from, b = self.to;
    NSRect f = NSMakeRect(a.origin.x + (b.origin.x - a.origin.x) * g, a.origin.y + (b.origin.y - a.origin.y) * g, MAX(1, a.size.width + (b.size.width - a.size.width) * g), MAX(1, a.size.height + (b.size.height - a.size.height) * g));
    CGFloat bend = MIN(MIN(f.size.width, f.size.height) / 2, kFace + (kBend - kFace) * MIN(1, in * 1.6));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.glass.frame = self.clip.frame = self.face.frame = f;
    bend_glass(self.glass, bend);
    self.clip.layer.cornerRadius = self.face.layer.cornerRadius = bend;
    self.glass.alphaValue = turned;
    self.face.alphaValue = 1 - turned;
    // The list goes along with the choice in the button, which is one of its lines all the way.
    NSInteger now = MAX(0, own ? own.indexOfSelectedItem : self.sel);
    CGFloat x = a.origin.x + kFirst - kPad - kWords, top = NSMidY(a) + kPad + (now + 0.5) * kLine;
    if (bloodcast_from_right()) x = NSMaxX(a) - kFirst + kPad + kWords - b.size.width;
    x += (b.origin.x - x) * in;
    top += (NSMaxY(b) + self.above - top) * in;
    self.sheet.frame = NSMakeRect(x - f.origin.x, top - self.tall - f.origin.y, b.size.width, self.tall);
    [self edge:rest];
    for (NSInteger i = 0; i < (NSInteger)self.lines.count; i++) self.lines[(NSUInteger)i].alphaValue = i == now ? 1 : rest;
    self.mark.alphaValue = self.lit.alphaValue = rest;
    self.arrows.frame = NSMakeRect(bloodcast_from_right() ? NSMinX(a) + 4 : NSMaxX(a) - 24, NSMidY(a) - 10, 20, 20);
    self.arrows.alphaValue = 1 - turned;
    own.alphaValue = 0;
    [CATransaction commit];
}
- (void)light:(NSInteger)i jump:(BOOL)jump {
    self.sel = i;
    self.lit.hidden = i < 0;
    if (i < 0) return;
    NSRect to = self.lines[(NSUInteger)i].frame;
    if (jump || still()) { self.lit.frame = to; return; }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) {
        c.duration = 0.16;
        c.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.9 :0.25 :1];
        self.lit.animator.frame = to;
    }];
}
- (NSInteger)row_at_pointer {
    return [self row_at:[self.panel convertPointFromScreen:self.at]];
}
- (NSInteger)row_at:(NSPoint)at {
    // The list goes on out of sight.
    if (!NSPointInRect(at, self.to)) return -1;
    NSPoint p = [self.sheet convertPoint:at fromView:nil];
    for (NSUInteger i = 0; i < self.lines.count; i++) if (NSPointInRect(p, self.lines[i].frame)) return (NSInteger)i;
    return -1;
}
- (void)point {
    NSInteger i = [self row_at_pointer];
    if (self.open && i >= 0 && i != self.sel) [self light:i jump:NO];
}
- (void)move:(NSInteger)to {
    NSInteger n = (NSInteger)self.lines.count;
    if (!n) return;
    [self light:MAX(0, MIN(n - 1, to)) jump:NO];
    [self reveal];
    announce(self.owner.window, [NSString stringWithFormat:@"%@, %ld of %ld", self.lines[(NSUInteger)self.sel].accessibilityLabel, (long)self.sel + 1, (long)n]);
}
// Scrolls as little as it takes to have the lit line in full, and a part of the next one.
- (void)reveal {
    CGFloat y = kPad + self.sel * kLine, high = self.to.size.height;
    if (y - kLine / 2 < self.above) [self scroll_by:y - kLine / 2 - self.above]; else if (y + kLine * 1.5 > self.above + high) [self scroll_by:y + kLine * 1.5 - self.above - high];
}
// While one press goes past the top or the bottom, the list comes along.
- (void)drag:(NSPoint)p {
    p = [self.panel convertPointFromScreen:p];
    CGFloat over = p.y > NSMaxY(self.to) - 10 ? NSMaxY(self.to) - 10 - p.y : p.y < NSMinY(self.to) + 10 ? NSMinY(self.to) + 10 - p.y : 0;
    if (!self.went || !over || self.tall <= self.to.size.height) { [self.pull invalidate]; self.pull = nil; return; }
    if (self.pull) return;
    __weak BloodcastMenu *me = self;
    self.pull = [NSTimer timerWithTimeInterval:1 / 60.0 repeats:YES block:^(NSTimer *t) {
        if (!me.open) { [t invalidate]; return; }
        CGFloat y = [me.panel convertPointFromScreen:me.at].y;
        [me scroll_by:y > NSMidY(me.to) ? -MIN(12, MAX(2, (y - NSMaxY(me.to) + 10) / 4)) : MIN(12, MAX(2, (NSMinY(me.to) + 10 - y) / 4))];
        [me point];
    }];
    [NSRunLoop.mainRunLoop addTimer:self.pull forMode:NSRunLoopCommonModes];
}
- (void)take:(NSInteger)i {
    BloodcastPopup *b = self.owner;
    BOOL other = b.window && i >= 0 && i < b.numberOfItems && i != b.indexOfSelectedItem;
    if (other) { [b selectItemAtIndex:i]; [self light:i jump:YES]; }
    [self fold];
    if (other) [b sendAction:b.action to:b.target];
}
// What happens in the app while the menu is open. Everything the menu has a use for is its own.
- (NSEvent *)see:(NSEvent *)e {
    if (!self.open) return e;
    if (e.type == NSEventTypeKeyDown) {
        if (e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl)) { [self fold]; return e; }
        unichar c = e.charactersIgnoringModifiers.length ? [e.charactersIgnoringModifiers characterAtIndex:0] : 0;
        if (c == 27 || c == '\t' || c == NSBackTabCharacter) [self fold];
        else if (c == '\r' || c == 3 || c == ' ') [self take:self.sel];
        else if (c == NSUpArrowFunctionKey) [self move:self.sel - 1];
        else if (c == NSDownArrowFunctionKey) [self move:self.sel + 1];
        else if (c == NSHomeFunctionKey) [self move:0];
        else if (c == NSEndFunctionKey) [self move:(NSInteger)self.lines.count - 1];
        else if (c == NSPageUpFunctionKey) [self move:self.sel - (NSInteger)(self.to.size.height / kLine) + 1];
        else if (c == NSPageDownFunctionKey) [self move:self.sel + (NSInteger)(self.to.size.height / kLine) - 1];
        else {
            // A letter goes to the next choice that starts with it.
            NSString *k = e.characters;
            for (NSUInteger i = 1; k.length && i <= self.lines.count; i++) {
                NSUInteger at = ((NSUInteger)MAX(self.sel, 0) + i) % self.lines.count;
                if ([self.lines[at].accessibilityLabel rangeOfString:k options:NSCaseInsensitiveSearch | NSAnchoredSearch].length) { [self move:(NSInteger)at]; break; }
            }
        }
        return nil;
    }
    self.at = place_of(e);
    if (e.type == NSEventTypeMouseMoved) { [self point]; return e; }
    if (e.type == NSEventTypeScrollWheel) {
        [self scroll_by:-(e.hasPreciseScrollingDeltas ? e.scrollingDeltaY : e.scrollingDeltaY * kLine)];
        [self point];
        return nil;
    }
    NSPoint p = self.at;
    if (e.type == NSEventTypeLeftMouseDragged) {
        // One press can open the menu and choose.
        if (hypot(p.x - self.pressed.x, p.y - self.pressed.y) > 5) self.went = YES;
        [self drag:p];
        [self point];
        return nil;
    }
    if (e.type == NSEventTypeLeftMouseUp) {
        [self.pull invalidate];
        self.pull = nil;
        if (self.went) { NSInteger i = [self row_at_pointer]; if (i >= 0) [self take:i]; else [self fold]; }
        self.went = NO;
        return nil;
    }
    // A press outside only closes the menu.
    if (e.type == NSEventTypeLeftMouseDown && NSPointInRect([self.panel convertPointFromScreen:p], self.to)) { self.went = YES; return nil; }
    [self fold];
    return nil;
}
- (void)fold {
    if (!self.open) return;
    self.open = NO;
    if (self.watch) [NSEvent removeMonitor:self.watch];
    self.watch = nil;
    [self.pull invalidate];
    self.pull = nil;
    [self.spring go:0];
}
- (void)end {
    self.open = NO;
    if (self.watch) [NSEvent removeMonitor:self.watch];
    self.watch = nil;
    [self.pull invalidate];
    self.pull = nil;
    [self.spring stop];
    self.owner.alphaValue = 1;
    [self.panel.parentWindow removeChildWindow:self.panel];
    [self.panel orderOut:nil];
    if (g_menu == self) g_menu = nil;
}
@end

@implementation BloodcastPopup
- (void)unfold {
    if (g_menu.owner == self && g_menu.open) return;
    [g_menu end];
    g_menu = [BloodcastMenu new];
    [g_menu open:self];
}
- (void)mouseDown:(NSEvent *)e { (void)e; if (self.enabled) [self unfold]; }
- (void)performClick:(id)sender { (void)sender; [self unfold]; }
- (BOOL)accessibilityPerformPress { [self unfold]; return YES; }
- (BOOL)accessibilityPerformShowMenu { [self unfold]; return YES; }
// The open menu is a window of its own, where nobody who has the screen read would look for it.
// What is read of a button is its cell, which is among its children.
- (NSArray *)accessibilityChildren {
    NSArray *own = [super accessibilityChildren] ?: @[];
    return g_menu.owner == self && g_menu.open ? [own arrayByAddingObject:g_menu.sheet] : own;
}
- (void)keyDown:(NSEvent *)e {
    unichar c = e.charactersIgnoringModifiers.length ? [e.charactersIgnoringModifiers characterAtIndex:0] : 0;
    if (c == ' ' || c == NSUpArrowFunctionKey || c == NSDownArrowFunctionKey) [self unfold]; else [super keyDown:e];
}
@end

#pragma mark Aliases

// A field for an alias. It opens its pill when it gets the keyboard.
@interface BloodcastAlias : NSTextField
@property(nonatomic, copy) void (^begin)(void);
@end
@implementation BloodcastAlias
- (BOOL)becomeFirstResponder {
    BOOL yes = [super becomeFirstResponder];
    if (yes && self.begin) self.begin();
    return yes;
}
@end

// A row of the Shortcuts page: what it is for, the button that records, and a pill of glass with the alias, which slides
// out from behind the button while there is a use for it. The name has all the room that the pill leaves.
@interface BloodcastBind : NSTableCellView
@property(nonatomic) BloodcastKeys *keys;
@property(nonatomic) NSView *pill;
@property(nonatomic) BloodcastAlias *alias;
@property(nonatomic) NSLayoutConstraint *wide;
@property(nonatomic) NSTextField *name, *kind;
@property(nonatomic, copy) NSString *target;
@end
@implementation BloodcastBind
- (instancetype)initWithFrame:(NSRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.keys = [[BloodcastKeys alloc] initWithTarget:@""];
    self.alias = [BloodcastAlias textFieldWithString:@""];
    self.alias.placeholderString = W(@"Add an alias");
    self.alias.usesSingleLineMode = YES;
    self.alias.cell.scrollable = YES;
    self.pill = [BloodcastWell with:self.alias high:26];
    self.pill.wantsLayer = YES;
    self.pill.layer.masksToBounds = YES;
    self.pill.layer.cornerRadius = 13;
    __weak BloodcastBind *me = self;
    self.keys.tab = ^{ [me.window makeFirstResponder:me.alias]; };
    [self.alias setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self addSubview:self.pill];
    [self addSubview:self.keys];
    NSImageView *i = [NSImageView new];
    i.translatesAutoresizingMaskIntoConstraints = NO;
    i.imageScaling = NSImageScaleProportionallyDown;
    i.contentTintColor = NSColor.secondaryLabelColor;
    self.imageView = i;
    self.name = label(@"", 13, TYPE_TEXT, NSColor.labelColor);
    self.kind = label(@"", 11, TYPE_NOTE, NSColor.secondaryLabelColor);
    // A name that is cut off is there in full under the pointer.
    self.name.allowsExpansionToolTips = self.kind.allowsExpansionToolTips = YES;
    self.textField = self.name;
    NSStackView *words = [NSStackView stackViewWithViews:@[self.name, self.kind]];
    words.orientation = NSUserInterfaceLayoutOrientationVertical;
    words.alignment = NSLayoutAttributeLeading;
    words.spacing = 0;
    words.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:i];
    [self addSubview:words];
    self.wide = [self.pill.widthAnchor constraintEqualToConstant:0];
    NSLayoutConstraint *end = [self.alias.trailingAnchor constraintEqualToAnchor:self.pill.trailingAnchor constant:-5];
    end.priority = NSLayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [i.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:2], [i.widthAnchor constraintEqualToConstant:24], [i.heightAnchor constraintEqualToConstant:24], [i.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [words.leadingAnchor constraintEqualToAnchor:i.trailingAnchor constant:8], [words.trailingAnchor constraintLessThanOrEqualToAnchor:self.pill.leadingAnchor constant:-8], [words.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        self.wide, end, [self.keys.widthAnchor constraintEqualToConstant:128],
        [self.keys.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-4], [self.keys.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [self.pill.trailingAnchor constraintEqualToAnchor:self.keys.leadingAnchor constant:-8], [self.pill.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [self.alias.leadingAnchor constraintEqualToAnchor:self.pill.leadingAnchor constant:9],
    ]];
    return self;
}
// Opens the pill for typing, or closes it around the alias there is, or away.
- (void)slide:(BOOL)out jump:(BOOL)jump {
    NSString *a = self.alias.stringValue;
    CGFloat to = out ? 140 : a.length ? MIN(140, ceil([a sizeWithAttributes:@{NSFontAttributeName: self.alias.font}].width) + 23) : 0;
    self.alias.editable = self.alias.selectable = to > 0;
    self.pill.accessibilityHidden = to <= 0;
    if (self.wide.constant == to && self.pill.hidden == (to <= 0)) return;
    if (jump || still()) { self.wide.constant = to; self.pill.alphaValue = to > 0; self.pill.hidden = to <= 0; return; }
    self.pill.hidden = NO;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) {
        c.duration = to > 0 ? 0.38 : 0.24;
        c.timingFunction = to > 0 ? [CAMediaTimingFunction functionWithControlPoints:0.25 :1.35 :0.45 :1] : [CAMediaTimingFunction functionWithControlPoints:0.4 :0 :0.2 :1];
        self.wide.animator.constant = to;
        self.pill.animator.alphaValue = to > 0;
    } completionHandler:^{ if (self.wide.constant <= 0) self.pill.hidden = YES; }];
}
@end

#pragma mark The icon

// Bloodcast's icon on the About page, in one of the styles that macOS has for icons.
@interface BloodcastMark : NSButton
// 0 is the app's icon as macOS shows it.
@property(nonatomic) NSInteger style;
@property(nonatomic, readonly) NSInteger present;
@end
@implementation BloodcastMark
// The style that macOS shows now, as the user chose it in System Settings, so that the first click changes something.
- (NSInteger)present {
    NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:@"AppleIconAppearanceTheme"] ?: @"";
    if ([theme hasPrefix:@"Clear"]) return 3;
    if ([theme hasPrefix:@"Tinted"]) return 4;
    return [theme hasSuffix:@"Dark"] || (![theme hasSuffix:@"Light"] && is_dark(self.effectiveAppearance)) ? 2 : 1;
}
- (void)show {
    self.accessibilityLabel = W(@"Icon of Bloodcast");
    NSArray<NSString *> *names = @[W(@"As in the Dock"), W(@"Light"), W(@"Dark"), WM(@"Clear", @"look"), W(@"Tinted")];
    self.toolTip = self.accessibilityValue = names[(NSUInteger)self.style];
    NSString *file = @[@"", @"Light", @"Dark", is_dark(self.effectiveAppearance) ? @"ClearDark" : @"ClearLight", @"Tinted"][(NSUInteger)self.style];
    NSString *path = file.length ? [NSBundle.mainBundle pathForResource:file ofType:@"png" inDirectory:@"icons"] : nil;
    // The clear one lets the glass of the window through.
    self.alphaValue = self.style == 3 ? 0.72 : 1;
    NSImage *one = path ? [[NSImage alloc] initWithContentsOfFile:path] : nil;
    // As large as the app's icon, which has room around it.
    if (one) { self.image = [NSImage imageWithSize:NSMakeSize(80, 80) flipped:NO drawingHandler:^BOOL(NSRect r) { [one drawInRect:NSInsetRect(r, 8, 8)]; return YES; }]; return; }
    // Not applicationIconImage, which can hold up the window for minutes when macOS is slow to make it.
    __weak BloodcastMark *later = self;
    bloodcast_file_icon(NSBundle.mainBundle.bundlePath, 80, self.window.backingScaleFactor ?: 2.0, ^(NSImage *i) { if (!later.style) later.image = i; });
}
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; if (self.style == 3) [self show]; }
@end

#pragma mark The window

// What came of the last change, over the page. A press on it goes to what is below.
@interface BloodcastNote : NSVisualEffectView
@end
@implementation BloodcastNote
- (NSView *)hitTest:(NSPoint)p { (void)p; return nil; }
@end

// A page starts at its top.
@interface BloodcastPage : NSView
@end
@implementation BloodcastPage
- (BOOL)isFlipped { return YES; }
@end

@interface BloodcastSettings : NSObject <NSWindowDelegate, NSToolbarDelegate, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate>
@property(nonatomic) NSWindow *window;
@property(nonatomic) NSTableView *side, *table;
@property(nonatomic) NSTextField *find, *find_target;
@property(nonatomic) NSPopUpButton *shown;
// The row whose alias can be typed, and the keys that the recording one had.
@property(nonatomic, copy) NSString *opened, *keys_before;
// The files that buttons edit, with what the rows of those are called, and what is wrong in any file.
@property(nonatomic) NSMutableDictionary<NSString *, NSString *> *files, *titles;
@property(nonatomic) NSArray<NSString *> *problems;
@property(nonatomic) NSScrollView *scroll, *grid;
@property(nonatomic) NSView *content, *head;
@property(nonatomic) NSToolbarItemGroup *ways;
// How wide the room before them is.
@property(nonatomic) NSLayoutConstraint *room;
@property(nonatomic) NSTextField *note, *none, *name;
@property(nonatomic) BloodcastCard *pill;
@property(nonatomic) NSUInteger notes;
@property(nonatomic) NSView *note_box;
@property(nonatomic) NSArray<NSArray<NSString *> *> *pages, *rows, *sides;
@property(nonatomic) NSMutableDictionary<NSString *, NSView *> *controls;
@property(nonatomic) NSMutableDictionary<NSString *, NSTextField *> *subs;
@property(nonatomic, copy) NSString *shape, *shown_note, *recording, *where, *last;
@property(nonatomic) BOOL filling, fresh;
// One more than the turn of the language that the window is in, so that 0 is none.
@property(nonatomic) uint32_t worded;
// Whether it was made for a language that starts from the right.
@property(nonatomic) BOOL from_right;
// While the palette turns into this window, or back: where it was, where this one belongs, and what moves in.
@property(nonatomic) BloodcastSpring *flow;
@property(nonatomic) NSRect flow_from, flow_to;
@property(nonatomic) BloodcastShade *shade;
@property(nonatomic) NSView *left, *right;
@property(nonatomic) NSLayoutConstraint *left_at, *right_at;
// Whether it came out of the palette, so that Esc leads back there.
@property(nonatomic) BOOL came, appears, handed;
@end

@interface BloodcastSettings (Flow)
- (void)step_out;
- (void)flow:(CGFloat)goal;
- (void)flow_to:(CGFloat)g;
@end

#pragma mark Editor

// Lies over the window while the editor is open, dims what is below and keeps clicks from it.
@interface BloodcastVeil : NSView
@property(nonatomic, copy) void (^click)(void);
@end
@implementation BloodcastVeil
- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer { self.layer.backgroundColor = (is_dark(self.effectiveAppearance) ? [NSColor colorWithWhite:0 alpha:0.45] : [NSColor colorWithWhite:0.93 alpha:0.6]).CGColor; }
- (void)mouseDown:(NSEvent *)e { (void)e; self.click(); }
- (void)rightMouseDown:(NSEvent *)e { (void)e; }
- (void)scrollWheel:(NSEvent *)e { (void)e; }
- (BOOL)isAccessibilityElement { return NO; }
@end

typedef NS_ENUM(NSInteger, Question) { AskNothing, AskLeave, AskTheirs };

// A text file of the user's, edited in Settings. Its glass grows out of the button that opened it. Nothing that was
// typed gets lost: a file that changed meanwhile is never written over unasked, and what is not saved yet is also kept
// in a draft beside the file, which comes back when the editor opens again.
@interface BloodcastEditor : NSObject <NSTextViewDelegate>
@property(nonatomic, copy) NSString *path, *key, *help;
@property(nonatomic) NSData *base;
@property(nonatomic) BOOL marked, dirty, saved, closing, locked;
@property(nonatomic) Question asks;
@property(nonatomic, copy) void (^then)(void);
@property(nonatomic) NSArray<NSString *> *problems;
@property(nonatomic) BloodcastVeil *veil;
@property(nonatomic) NSView *glass, *clip, *sheet;
@property(nonatomic) NSTextView *text;
@property(nonatomic) NSTextField *foot;
@property(nonatomic) NSButton *save, *yes, *no;
@property(nonatomic) BloodcastSpring *spring;
@property(nonatomic) NSRect from;
@end
static BloodcastEditor *g_editor;

@implementation BloodcastEditor

- (NSString *)real { return self.path.stringByResolvingSymlinksInPath; }
- (NSString *)draft { return [self.path.stringByDeletingLastPathComponent stringByAppendingPathComponent:[NSString stringWithFormat:@".%@.draft", self.path.lastPathComponent]]; }

// Writes next to the file and then puts it in place, so that it is never half there. A link stays one, and who may read
// the file stays as it was.
static BOOL put_file(NSString *path, NSData *data, NSNumber *rights) {
    NSString *half = [path.stringByDeletingLastPathComponent stringByAppendingPathComponent:[NSString stringWithFormat:@".%@.%d.half", path.lastPathComponent, getpid()]];
    NSNumber *mode = rights ?: [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil][NSFilePosixPermissions] ?: @0644;
    [NSFileManager.defaultManager removeItemAtPath:half error:nil];
    if (![NSFileManager.defaultManager createFileAtPath:half contents:data attributes:@{NSFilePosixPermissions: mode}]) return NO;
    BOOL whole = [[NSData dataWithContentsOfFile:half] isEqualToData:data];
    if (whole && rename(half.fileSystemRepresentation, path.fileSystemRepresentation) == 0) return YES;
    [NSFileManager.defaultManager removeItemAtPath:half error:nil];
    return NO;
}

// The words in `data`, or nil when it is not text. Some editors start a file with a mark, which stays in the file.
- (NSString *)words:(NSData *)data {
    self.marked = data.length >= 3 && !memcmp(data.bytes, "\xEF\xBB\xBF", 3);
    return [[NSString alloc] initWithData:self.marked ? [data subdataWithRange:NSMakeRange(3, data.length - 3)] : data encoding:NSUTF8StringEncoding];
}
- (NSData *)data {
    NSMutableData *d = [NSMutableData data];
    if (self.marked) [d appendBytes:"\xEF\xBB\xBF" length:3];
    [d appendData:[self.text.string dataUsingEncoding:NSUTF8StringEncoding]];
    return d;
}

- (NSButton *)button:(NSString *)title does:(SEL)what {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:what];
    b.font = bloodcast_font(13, TYPE_TEXT);
    b.focusRingType = NSFocusRingTypeNone;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    [b setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    return b;
}

- (void)open:(NSButton *)b path:(NSString *)path title:(NSString *)title help:(NSString *)help {
    self.path = path;
    self.key = [@"push:" stringByAppendingString:b.identifier];
    self.help = help;
    NSView *root = b.window.contentView;
    self.veil = [BloodcastVeil new];
    self.veil.wantsLayer = YES;
    self.veil.frame = root.bounds;
    self.veil.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    __weak BloodcastEditor *me = self;
    self.veil.click = ^{ [me leave:nil]; };
    [root addSubview:self.veil];
    self.glass = glass_of(14);
    [self.veil addSubview:self.glass];
    self.clip = [NSView new];
    self.clip.wantsLayer = YES;
    self.clip.layer.masksToBounds = YES;
    self.clip.layer.cornerCurve = kCACornerCurveContinuous;
    [self.veil addSubview:self.clip];
    self.sheet = [NSView new];
    self.sheet.wantsLayer = YES;
    [self.clip addSubview:self.sheet];

    NSTextField *name = label(title, 14, TYPE_LABEL, NSColor.labelColor), *file = label(path.lastPathComponent, 11, TYPE_NOTE, NSColor.secondaryLabelColor);
    name.accessibilityRole = @"AXHeading";
    self.save = [self button:W(@"Save") does:@selector(write:)];
    self.save.keyEquivalent = @"s";
    self.save.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    BloodcastPlus *shut = [BloodcastPlus buttonWithImage:[NSImage imageWithSystemSymbolName:@"xmark" accessibilityDescription:nil] target:self action:@selector(shut:)];
    shut.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightSemibold];
    shut.bezelStyle = NSBezelStyleCircular;
    shut.controlSize = NSControlSizeLarge;
    shut.focusRingType = NSFocusRingTypeNone;
    shut.toolTip = shut.accessibilityLabel = W(@"Close");
    shut.translatesAutoresizingMaskIntoConstraints = NO;
    self.yes = [self button:@"" does:@selector(agree:)];
    self.no = [self button:@"" does:@selector(refuse:)];
    self.foot = label(@"", 11, TYPE_NOTE, NSColor.secondaryLabelColor);

    // The words lie on a card, so that they can be read over anything.
    BloodcastCard *card = [BloodcastCard with:FaceCard];
    NSScrollView *scroll = [NSScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = scroll.hasHorizontalScroller = YES;
    scroll.autohidesScrollers = YES;
    NSTextView *t = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
    self.text = t;
    t.delegate = self;
    t.richText = t.importsGraphics = NO;
    t.allowsUndo = YES;
    t.drawsBackground = NO;
    t.focusRingType = NSFocusRingTypeNone;
    t.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
    t.textColor = NSColor.labelColor;
    t.insertionPointColor = NSColor.labelColor;
    t.automaticQuoteSubstitutionEnabled = t.automaticDashSubstitutionEnabled = t.automaticTextReplacementEnabled = t.automaticSpellingCorrectionEnabled = t.automaticLinkDetectionEnabled = t.automaticDataDetectionEnabled = NO;
    t.continuousSpellCheckingEnabled = t.grammarCheckingEnabled = NO;
    t.automaticTextCompletionEnabled = NO;
    if (@available(macOS 15.0, *)) t.writingToolsBehavior = NSWritingToolsBehaviorNone;
    t.textContainerInset = NSMakeSize(8, 12);
    // Lines go on to the right, as the parts of one belong side by side, and Tab leaves room between those.
    t.verticallyResizable = t.horizontallyResizable = YES;
    t.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    t.autoresizingMask = NSViewWidthSizable;
    t.textContainer.widthTracksTextView = NO;
    t.textContainer.containerSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    NSMutableParagraphStyle *lines = [NSMutableParagraphStyle new];
    lines.tabStops = @[];
    lines.defaultTabInterval = 88;
    lines.lineSpacing = 4;
    t.defaultParagraphStyle = lines;
    t.typingAttributes = @{NSFontAttributeName: t.font, NSForegroundColorAttributeName: NSColor.labelColor, NSParagraphStyleAttributeName: lines};
    t.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", title, path.lastPathComponent];
    scroll.documentView = t;
    [card addSubview:scroll];
    NSStackView *head = [NSStackView stackViewWithViews:@[name, file]];
    head.orientation = NSUserInterfaceLayoutOrientationVertical;
    head.alignment = NSLayoutAttributeLeading;
    head.spacing = 1;
    head.translatesAutoresizingMaskIntoConstraints = NO;
    NSView *v = self.sheet;
    for (NSView *x in @[head, self.save, shut, card, self.foot, self.no, self.yes]) [v addSubview:x];
    [self.foot setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSLayoutConstraint *room = [self.foot.trailingAnchor constraintLessThanOrEqualToAnchor:self.no.leadingAnchor constant:-10];
    [NSLayoutConstraint activateConstraints:@[
        [head.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:22], [head.centerYAnchor constraintEqualToAnchor:v.topAnchor constant:30],
        [shut.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-16], [shut.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [self.save.trailingAnchor constraintEqualToAnchor:shut.leadingAnchor constant:-10], [self.save.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [card.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:8], [card.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-8],
        [card.topAnchor constraintEqualToAnchor:v.topAnchor constant:58], [card.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-42],
        [scroll.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:8], [scroll.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8],
        [scroll.topAnchor constraintEqualToAnchor:card.topAnchor constant:2], [scroll.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-6],
        [self.foot.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:22], [self.foot.centerYAnchor constraintEqualToAnchor:v.bottomAnchor constant:-21], room,
        [self.yes.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-16], [self.yes.centerYAnchor constraintEqualToAnchor:self.foot.centerYAnchor],
        [self.no.trailingAnchor constraintEqualToAnchor:self.yes.leadingAnchor constant:-8], [self.no.centerYAnchor constraintEqualToAnchor:self.foot.centerYAnchor],
    ]];

    [self read];
    self.from = [b convertRect:b.bounds toView:self.veil];
    for (NSView *x in root.subviews) if (x != self.veil) x.accessibilityHidden = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resized:) name:NSViewFrameDidChangeNotification object:self.veil];
    self.veil.postsFrameChangedNotifications = YES;
    self.spring = [BloodcastSpring on:self.veil draw:^{ [me draw]; } done:^{ if (me.closing) [me end]; }];
    [self draw];
    [self.veil layoutSubtreeIfNeeded];
    [b.window makeFirstResponder:self.locked ? (NSView *)shut : t];
    [t setSelectedRange:NSMakeRange(0, 0)];
    [self.spring go:1];
}

// Takes in the file, and the draft of last time if there is one.
- (void)read {
    NSError *why = nil;
    NSFileManager *files = NSFileManager.defaultManager;
    self.base = [NSData dataWithContentsOfFile:self.real options:0 error:&why];
    NSString *words = self.base ? [self words:self.base] : @"";
    self.locked = !words || (!self.base && [files fileExistsAtPath:self.real]);
    self.text.editable = !self.locked;
    [self fill:words ?: @""];
    self.dirty = NO;
    NSString *left = self.locked ? nil : [NSString stringWithContentsOfFile:self.draft encoding:NSUTF8StringEncoding error:nil];
    if (left && ![left isEqualToString:self.text.string]) {
        // What is in the file now may be newer than the draft, so then saving asks first.
        NSDate *then = [files attributesOfItemAtPath:self.draft error:nil].fileModificationDate, *now = [files attributesOfItemAtPath:self.real error:nil].fileModificationDate;
        if (now && [now compare:then] == NSOrderedDescending) self.base = nil;
        [self fill:left];
        self.dirty = YES;
        [self tell_foot];
        self.foot.stringValue = W(@"What you had not saved is back");
        return;
    }
    [self tell_foot];
}
- (void)fill:(NSString *)words {
    [self.text.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:words attributes:self.text.typingAttributes]];
    [self.text.undoManager removeAllActions];
}

// What the line at the bottom says, with a button for each answer when it asks.
- (void)tell_foot {
    NSString *say = self.help, *yes = @"", *no = @"";
    BOOL bad = NO;
    if (self.locked) { say = W(@"This file is not plain text, so Bloodcast leaves it alone"); bad = YES; }
    else if (self.asks == AskLeave) { say = W(@"Save what you changed?"); yes = W(@"Save"); no = W(@"Don’t Save"); }
    else if (self.asks == AskTheirs) { say = W(@"Another app changed this file"); bad = YES; yes = W(@"Keep Mine"); no = W(@"Load Theirs"); }
    else if (self.dirty) say = W(@"Not saved yet");
    else if (self.problems.count) { say = [W(@"Saved, but {1}") stringByReplacingOccurrencesOfString:@"{1}" withString:self.problems[0]]; bad = YES; if (!self.saved) say = [self.problems[0] stringByReplacingCharactersInRange:NSMakeRange(0, MIN(1, self.problems[0].length)) withString:[self.problems[0] substringToIndex:MIN(1, self.problems[0].length)].uppercaseString]; }
    else if (self.saved) say = W(@"Saved");
    BOOL news = ![say isEqualToString:self.foot.stringValue];
    self.foot.stringValue = self.foot.toolTip = say;
    self.foot.textColor = bad ? NSColor.systemRedColor : NSColor.secondaryLabelColor;
    self.yes.title = yes;
    self.no.title = no;
    self.yes.hidden = self.no.hidden = !yes.length;
    // Return may still come from typing, so it never writes over another app's changes.
    self.yes.keyEquivalent = self.asks == AskLeave ? @"\r" : @"";
    self.save.enabled = self.dirty && self.asks == AskNothing;
    self.text.editable = !self.locked && self.asks == AskNothing;
    if (news && self.spring) announce(self.veil.window, say);
}

// The problems that Bloodcast found in its files. Those of this one are shown, and the line of the first is marked.
- (void)found:(NSArray<NSString *> *)all {
    NSMutableArray *own = [NSMutableArray array];
    NSString *start = [self.path.lastPathComponent stringByAppendingString:@": "];
    for (NSString *p in all) if ([p hasPrefix:start]) [own addObject:[p substringFromIndex:start.length]];
    self.problems = own;
    if (self.asks != AskNothing || self.dirty) return;
    [self tell_foot];
    [self mark_line];
}
- (void)mark_line {
    NSLayoutManager *l = self.text.layoutManager;
    NSString *s = self.text.string;
    [l removeTemporaryAttribute:NSBackgroundColorAttributeName forCharacterRange:NSMakeRange(0, s.length)];
    NSScanner *scan = [NSScanner scannerWithString:self.problems.firstObject ?: @""];
    NSInteger n = 0;
    while (!scan.atEnd) {
        if (![scan scanUpToString:@"line " intoString:NULL] && scan.scanLocation) break;
        if ([scan scanString:@"line " intoString:NULL] && [scan scanInteger:&n]) break;
    }
    if (n < 1) return;
    NSUInteger at = 0;
    while (--n > 0 && at < s.length) at = NSMaxRange([s lineRangeForRange:NSMakeRange(at, 0)]);
    if (at >= s.length) return;
    NSRange line = [s lineRangeForRange:NSMakeRange(at, 0)];
    [l addTemporaryAttribute:NSBackgroundColorAttributeName value:[NSColor.systemRedColor colorWithAlphaComponent:0.22] forCharacterRange:line];
    [self.text scrollRangeToVisible:NSMakeRange(line.location, 0)];
}

- (void)textDidChange:(NSNotification *)n {
    (void)n;
    BOOL was = self.dirty;
    self.dirty = ![self.data isEqualToData:self.base ?: NSData.data];
    self.saved = NO;
    if (!was && self.dirty) [self.text.layoutManager removeTemporaryAttribute:NSBackgroundColorAttributeName forCharacterRange:NSMakeRange(0, self.text.string.length)];
    [self tell_foot];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(keep) object:nil];
    [self performSelector:@selector(keep) withObject:nil afterDelay:0.6];
}
// Keeps what is not saved yet, or drops the draft when all is.
- (void)keep {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(keep) object:nil];
    if (self.locked) return;
    NSFileManager *files = NSFileManager.defaultManager;
    if (!self.dirty) { [files removeItemAtPath:self.draft error:nil]; return; }
    put_file(self.draft, [self.text.string dataUsingEncoding:NSUTF8StringEncoding], @0600);
    // The file changed since it was read. The draft then counts as older, so that saving asks the next time too.
    if (![self same]) [files setAttributes:@{NSFileModificationDate: [NSDate dateWithTimeIntervalSince1970:0]} ofItemAtPath:self.draft error:nil];
}

// Whether the file is still as it was when it was read.
- (BOOL)same {
    NSData *now = [NSData dataWithContentsOfFile:self.real];
    if (!now && !self.base) return ![NSFileManager.defaultManager fileExistsAtPath:self.real];
    return now && self.base && [now isEqualToData:self.base];
}
- (void)write:(id)sender { (void)sender; if (self.dirty && self.asks == AskNothing) [self write_over:NO]; }
- (BOOL)write_over:(BOOL)theirs {
    if (!theirs && ![self same]) { self.asks = AskTheirs; [self tell_foot]; return NO; }
    self.asks = AskNothing;
    NSData *d = self.data;
    if (!put_file(self.real, d, nil)) {
        [self tell_foot];
        self.foot.stringValue = W(@"Could not be saved. What you typed is still here");
        self.foot.textColor = NSColor.systemRedColor;
        announce(self.veil.window, self.foot.stringValue);
        self.then = nil;
        return NO;
    }
    self.base = d;
    self.dirty = NO;
    self.saved = YES;
    self.problems = nil;
    [self keep];
    [self tell_foot];
    tell(@"reload", @"");
    if (self.then) [self fold];
    return YES;
}
- (void)agree:(id)sender {
    (void)sender;
    BOOL theirs = self.asks == AskTheirs;
    self.asks = AskNothing;
    // Closing gives the keyboard back to the button that opened it.
    if ([self write_over:theirs] && !self.closing) [self.text.window makeFirstResponder:self.text];
}
- (void)refuse:(id)sender {
    (void)sender;
    Question q = self.asks;
    self.asks = AskNothing;
    self.dirty = NO;
    [self keep];
    if (q == AskLeave) { [self fold]; return; }
    self.then = nil;
    [self read];
    [self.text.window makeFirstResponder:self.text];
}
- (void)shut:(id)sender { (void)sender; [self leave:nil]; }

// Closes the editor and then does `then`. With changes it asks first; asked again, it goes on editing.
- (void)leave:(void (^)(void))then {
    if (self.closing) return;
    if (self.asks != AskNothing) {
        self.asks = AskNothing;
        self.then = nil;
        [self tell_foot];
        [self.text.window makeFirstResponder:self.text];
        return;
    }
    self.then = then ?: ^{};
    if (!self.dirty) { [self fold]; return; }
    self.asks = AskLeave;
    [self tell_foot];
    [self.veil.window makeFirstResponder:self.yes];
}
- (BOOL)textView:(NSTextView *)t doCommandBySelector:(SEL)what {
    (void)t;
    if (what == @selector(cancelOperation:) || what == @selector(complete:)) { [self leave:nil]; return YES; }
    return NO;
}

// The window has the keyboard again: the file may have been changed in another app meanwhile.
- (void)look {
    if (self.locked || self.closing || self.asks != AskNothing || [self same]) return;
    if (!self.dirty) { [self read]; return; }
    self.asks = AskTheirs;
    [self tell_foot];
}

- (void)resized:(NSNotification *)n { (void)n; [self draw]; }
- (void)draw {
    // The page below may have been laid out anew, with another button.
    NSView *b = g_settings.controls[self.key];
    if (b.window) self.from = [b convertRect:b.bounds toView:self.veil];
    CGFloat g = self.spring.grown, in = MAX(0, MIN(1, g));
    NSSize all = self.veil.bounds.size;
    NSRect a = self.from, to = NSMakeRect(bloodcast_from_right() ? 8 : kSide + 8, 8, all.width - kSide - 16, all.height - kTop - 10);
    NSRect f = NSMakeRect(a.origin.x + (to.origin.x - a.origin.x) * g, a.origin.y + (to.origin.y - a.origin.y) * g, MAX(1, a.size.width + (to.size.width - a.size.width) * g), MAX(1, a.size.height + (to.size.height - a.size.height) * g));
    CGFloat bend = MIN(MIN(f.size.width, f.size.height) / 2, 12 + 6 * in);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.glass.frame = self.clip.frame = f;
    bend_glass(self.glass, bend);
    self.clip.layer.cornerRadius = bend;
    self.sheet.frame = NSMakeRect(to.origin.x - f.origin.x, to.origin.y - f.origin.y, to.size.width, to.size.height);
    self.sheet.alphaValue = MAX(0, MIN(1, (in - 0.45) / 0.4));
    self.veil.alphaValue = MIN(1, in * 5 + (self.closing ? 0 : 0.2));
    [CATransaction commit];
}
- (void)fold {
    if (self.closing) return;
    self.closing = YES;
    [self keep];
    NSWindow *w = self.veil.window;
    for (NSView *x in w.contentView.subviews) x.accessibilityHidden = NO;
    [w makeFirstResponder:g_settings.controls[self.key]];
    [self.spring go:0];
}
- (void)end {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [self keep];
    [self.spring stop];
    [self.text.undoManager removeAllActions];
    [self.veil removeFromSuperview];
    if (g_editor == self) g_editor = nil;
    void (^then)(void) = self.then;
    self.then = nil;
    if (then) then();
}
@end

#pragma mark The window itself

// Whether the palette is turning into this window, and what the loop has to do next, see bloodcast_flow_state.
static BOOL g_flowing;
static uint64_t g_flow;

// The glass a whole window lies on, with the shade above it.
static NSView *bloodcast_window_glass(void) {
    NSView *v = [NSView new], *back = nil;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) {
        NSGlassEffectView *g = [NSGlassEffectView new];
        g.style = NSGlassEffectViewStyleClear;
        g.cornerRadius = 26;
        back = g;
    }
#endif
    if (!back) {
        NSVisualEffectView *e = [NSVisualEffectView new];
        e.material = NSVisualEffectMaterialUnderWindowBackground;
        e.blendingMode = NSVisualEffectBlendingModeBehindWindow;
        e.state = NSVisualEffectStateActive;
        back = e;
    }
    BloodcastShade *shade = [BloodcastShade new];
    shade.wantsLayer = YES;
    for (NSView *x in @[back, shade]) { x.frame = v.bounds; x.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; [v addSubview:x]; }
    return v;
}

// Has its scroll bar on the left in a language that starts from the right, as macOS does in one of its own.
@interface BloodcastScroll : NSScrollView
@end
@implementation BloodcastScroll
- (void)tile {
    [super tile];
    NSRect bar = self.verticalScroller.frame, in = self.contentView.frame;
    CGFloat w = self.bounds.size.width;
    if (!bloodcast_from_right() || NSMidX(bar) < w / 2) return;
    bar.origin.x = w - NSMaxX(bar);
    in.origin.x = w - NSMaxX(in);
    self.verticalScroller.frame = bar;
    self.contentView.frame = in;
}
@end

@interface BloodcastSettingsWindow : NSWindow
@property(nonatomic) BloodcastHalo *halo;
// Whether the keyboard got to where it is by Tab.
@property(nonatomic) BOOL tabbed;
@end
@implementation BloodcastSettingsWindow
// The buttons in its corner go with the sidebar.
- (NSUserInterfaceLayoutDirection)windowTitlebarLayoutDirection { return NSApp.userInterfaceLayoutDirection; }
// Esc leaves, as it always did, unless a field or a recording has a use for it.
- (void)cancelOperation:(id)sender { (void)sender; if (g_editor) [g_editor leave:nil]; else [(BloodcastSettings *)self.delegate step_out]; }
// The pill is brighter while the arrow keys go through the pages.
- (BOOL)makeFirstResponder:(NSResponder *)r {
    BOOL done = [super makeFirstResponder:r];
    BloodcastSettings *s = (BloodcastSettings *)self.delegate;
    s.pill.lit = self.firstResponder == s.side;
    NSEvent *e = NSApp.currentEvent;
    if (e.type == NSEventTypeKeyDown) { if (e.keyCode == 48) self.tabbed = YES; }
    else if (e.type == NSEventTypeLeftMouseDown || e.type == NSEventTypeLeftMouseUp) self.tabbed = NO;
    [self mark];
    return done;
}
// Moves the halo to what has the keyboard.
- (void)mark {
    [self.halo removeFromSuperview];
    self.halo = nil;
    NSView *v = (NSView *)self.firstResponder;
    if ([v isKindOfClass:NSText.class] && ((NSText *)v).fieldEditor) {
        ((NSText *)v).drawsBackground = NO;
        v = (NSView *)((NSText *)v).delegate;
    }
    if (!self.keyWindow || ![v isKindOfClass:NSControl.class] || [v isKindOfClass:NSTableView.class] || ![v isDescendantOf:self.contentView]) return;
    BOOL field = [v isKindOfClass:NSTextField.class];
    if (!field && (!self.tabbed || ([v isKindOfClass:BloodcastKeys.class] && ((BloodcastKeys *)v).recording))) return;
    CGFloat out = field ? 0 : 3;
    BOOL pill = [v.superview isKindOfClass:BloodcastWell.class];
    if (pill) v = v.superview;
    BloodcastHalo *h = [BloodcastHalo new];
    h.wantsLayer = YES;
    h.soft = field;
    h.radius = [v isKindOfClass:NSSwitch.class] || [v isKindOfClass:BloodcastLargeKeys.class] || [v isKindOfClass:BloodcastPlus.class] || pill ? 100 : field ? 6 : 9;
    h.translatesAutoresizingMaskIntoConstraints = NO;
    [v.superview addSubview:h positioned:NSWindowAbove relativeTo:v];
    [NSLayoutConstraint activateConstraints:@[
        [h.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:-out], [h.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:out],
        [h.topAnchor constraintEqualToAnchor:v.topAnchor constant:-out], [h.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:out],
    ]];
    self.halo = h;
}
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    if ([super performKeyEquivalent:e]) return YES;
    if ((e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagShift | NSEventModifierFlagOption | NSEventModifierFlagControl)) != NSEventModifierFlagCommand) return NO;
    NSString *k = e.charactersIgnoringModifiers;
    unichar c = k.length ? [k characterAtIndex:0] : 0;
    // As `shortcut_char` in prefs.blood does it: a digit that takes Shift goes by its place, and where the keyboard has no
    // Latin letters, Command types them.
    if (!is_plain(c) && c != '[' && c != ']') {
        static const unsigned short digits[] = { 18, 19, 20, 21, 23, 22 };
        for (int i = 0; i < 6; i++) if (e.keyCode == digits[i]) c = '1' + i;
        if (c >= 0x0370 && c < 0xF700) {
            NSString *other = [e charactersByApplyingModifiers:NSEventModifierFlagCommand].lowercaseString;
            unichar o = other.length == 1 ? [other characterAtIndex:0] : 0;
            if (is_plain(o) || o == '[' || o == ']') c = o;
        }
    }
    // The page below the editor stays.
    if (g_editor) return (c >= '1' && c <= '6') || c == '[' || c == ']' || c == 'r' || c == 'f' || c == 's';
    if (c >= '1' && c <= '6') tell([NSString stringWithFormat:@"page:%d", c - '1'], @"");
    else if (c == '[') tell(@"back", @"");
    else if (c == ']') tell(@"forward", @"");
    else if (c == 'r') tell(@"reload", @"");
    else if (c == 'f') {
        BloodcastSettings *s = (BloodcastSettings *)self.delegate;
        [self makeFirstResponder:s.grid.hidden ? s.find : s.find_target];
    } else return NO;
    return YES;
}
@end

static void forget_shown(void) { g_settings.last = nil; }


// Whether macOS still has to give Bloodcast the menu bar, now that it has a Dock icon.
static bool lacks_menu_bar(void) {
    return NSApp.activationPolicy == NSApplicationActivationPolicyRegular && NSWorkspace.sharedWorkspace.menuBarOwningApplication.processIdentifier != getpid();
}

// macOS gives the menu bar to an app as it comes to the front. One that is there already when it gets its Dock icon, as when the
// palette turns into Settings, has to come there once more: after the Dock, which shows nothing when it is in front.
static void bloodcast_ask_menu_bar(void) {
    if (NSApp.active && lacks_menu_bar()) [[NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.dock"].firstObject activateWithOptions:0];
}

// Brings a window in front of everything, and tries again until macOS has done it.
static void bloodcast_come_forward(NSWindow *w, int tries) {
    if (NSApp.hidden) [NSApp unhideWithoutActivation];
    if (w.miniaturized) [w deminiaturize:nil];
    [w makeKeyAndOrderFront:nil];
    [w orderFrontRegardless];
    if (!NSApp.active) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
        [NSRunningApplication.currentApplication activateWithOptions:NSApplicationActivateAllWindows];
    }
    if (tries <= 0) return;
    __weak NSWindow *same = w;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        // It may be closed by now.
        NSWindow *w = same;
        if (!w.visible || w.miniaturized || (bloodcast_palette_window().visible && !g_flowing)) return;
        if (!(NSApp.active && w.keyWindow && !NSApp.hidden && NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == getpid()) || lacks_menu_bar()) bloodcast_come_forward(w, tries - 1);
    });
}

@implementation BloodcastSettings

- (void)build {
    NSWindow *w = [[BloodcastSettingsWindow alloc] initWithContentRect:NSMakeRect(0, 0, 780, 560)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:YES];
    self.window = w;
    self.from_right = bloodcast_from_right();
    w.releasedWhenClosed = NO;
    w.title = W(@"Bloodcast Settings");
    w.delegate = self;
    w.toolbarStyle = NSWindowToolbarStyleUnified;
    w.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenNone;
    w.contentMinSize = NSMakeSize(700, 420);
    w.titleVisibility = NSWindowTitleHidden;
    w.titlebarAppearsTransparent = YES;
    w.opaque = NO;
    w.backgroundColor = NSColor.clearColor;
    w.movableByWindowBackground = YES;
    w.restorable = NO;

    NSView *all = [NSView new], *left = [self sidebar], *right = [self page], *glass = bloodcast_window_glass();
    for (NSView *v in @[glass, left, right]) { v.translatesAutoresizingMaskIntoConstraints = NO; [all addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [glass.leadingAnchor constraintEqualToAnchor:all.leadingAnchor], [glass.trailingAnchor constraintEqualToAnchor:all.trailingAnchor],
        [glass.topAnchor constraintEqualToAnchor:all.topAnchor], [glass.bottomAnchor constraintEqualToAnchor:all.bottomAnchor],
        self.left_at = [left.leadingAnchor constraintEqualToAnchor:all.leadingAnchor], [left.topAnchor constraintEqualToAnchor:all.topAnchor],
        [left.bottomAnchor constraintEqualToAnchor:all.bottomAnchor], [left.widthAnchor constraintEqualToConstant:kSide],
        [right.leadingAnchor constraintEqualToAnchor:all.leadingAnchor constant:kSide], [right.trailingAnchor constraintEqualToAnchor:all.trailingAnchor],
        self.right_at = [right.topAnchor constraintEqualToAnchor:all.topAnchor], [right.heightAnchor constraintEqualToAnchor:all.heightAnchor],
    ]];
    self.left = left;
    self.right = right;
    self.shade = (BloodcastShade *)glass.subviews.lastObject;
    w.contentView = all;

    NSToolbar *bar = [[NSToolbar alloc] initWithIdentifier:@"BloodcastSettings"];
    bar.delegate = self;
    bar.displayMode = NSToolbarDisplayModeIconOnly;
    bar.allowsUserCustomization = NO;
    w.toolbar = bar;
    [w setContentSize:NSMakeSize(780, 560)];
    // From the right, the toolbar of macOS starts below the buttons of the window instead of after them.
    [w layoutIfNeeded];
    NSView *room = self.room.firstItem;
    if (bloodcast_from_right() && room.window == w) self.room.constant += kSide + 12 - (w.frame.size.width - NSMinX([room convertRect:room.bounds toView:nil]));
    w.initialFirstResponder = self.side;
    // Pages come and go, and Tab has to find the controls of each.
    w.autorecalculatesKeyViewLoop = YES;
    self.controls = [NSMutableDictionary dictionary];
    self.subs = [NSMutableDictionary dictionary];
    self.files = [NSMutableDictionary dictionary];
    self.titles = [NSMutableDictionary dictionary];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(look_again:) name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
}

// The user wants more contrast, less glass, or no longer.
- (void)look_again:(NSNotification *)n {
    (void)n;
    self.shape = nil;
    for (NSView *v in self.window.contentView.subviews) for (NSView *x in v.subviews) { x.needsLayout = YES; x.needsDisplay = YES; }
    tell(@"look", @"");
}

- (NSView *)sidebar {
    NSView *v = [NSView new];
    // A pane of its own, whose corners share their centers with the window's.
    BloodcastCard *pane = [BloodcastCard with:FacePane];
    [v addSubview:pane];
    self.find = [NSTextField textFieldWithString:@""];
    self.find.delegate = self;
    BloodcastWell *find = [BloodcastWell search:self.find];
    self.side = [NSTableView new];
    self.side.style = NSTableViewStylePlain;
    self.side.backgroundColor = NSColor.clearColor;
    self.side.selectionHighlightStyle = NSTableViewSelectionHighlightStyleNone;
    self.side.focusRingType = NSFocusRingTypeNone;
    self.side.intercellSpacing = NSMakeSize(0, 2);
    self.side.headerView = nil;
    self.side.rowSizeStyle = NSTableViewRowSizeStyleCustom;
    self.side.rowHeight = kRowH;
    self.side.dataSource = self;
    self.side.delegate = self;
    self.side.allowsEmptySelection = YES;
    [self.side addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"page"]];
    // One pill glides to the chosen page, as the palette's highlight does.
    self.pill = [BloodcastCard with:FacePill];
    self.pill.translatesAutoresizingMaskIntoConstraints = YES;
    self.pill.hidden = YES;
    [self.side addSubview:self.pill positioned:NSWindowBelow relativeTo:nil];
    NSScrollView *list = [NSScrollView new];
    list.documentView = self.side;
    list.drawsBackground = NO;
    list.translatesAutoresizingMaskIntoConstraints = NO;
    [v addSubview:find];
    [v addSubview:list];
    [NSLayoutConstraint activateConstraints:@[
        [pane.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:kEdge], [pane.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [pane.topAnchor constraintEqualToAnchor:v.topAnchor constant:kEdge], [pane.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-kEdge],
        [find.topAnchor constraintEqualToAnchor:v.topAnchor constant:kTop],
        [find.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:kEdge + 10],
        [find.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-10],
        [list.topAnchor constraintEqualToAnchor:find.bottomAnchor constant:12],
        [list.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:kEdge + 8],
        [list.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-8],
        [list.bottomAnchor constraintEqualToAnchor:v.bottomAnchor],
    ]];
    return v;
}

- (NSView *)page {
    NSView *v = [NSView new];
    self.scroll = [BloodcastScroll new];
    self.scroll.hasVerticalScroller = YES;
    self.scroll.autohidesScrollers = YES;
    self.scroll.drawsBackground = NO;
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.scroll.automaticallyAdjustsContentInsets = NO;
    self.scroll.contentInsets = NSEdgeInsetsMake(kTop, 0, 0, 0);
    BloodcastFade *fade = [BloodcastFade new];
    fade.wantsLayer = YES;
    fade.translatesAutoresizingMaskIntoConstraints = NO;
    [fade addSubview:self.scroll];
    self.name = label(@"", 15, TYPE_LABEL, NSColor.labelColor);
    self.name.accessibilityRole = @"AXHeading";

    // The Shortcuts page: a table, with what narrows it above.
    self.head = [NSView new];
    self.head.translatesAutoresizingMaskIntoConstraints = NO;
    self.find_target = [NSTextField textFieldWithString:@""];
    self.find_target.delegate = self;
    BloodcastWell *find = [BloodcastWell search:self.find_target];
    self.shown = [[BloodcastPopup alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.shown.target = self;
    self.shown.focusRingType = NSFocusRingTypeNone;
    self.shown.action = @selector(narrow:);
    self.shown.translatesAutoresizingMaskIntoConstraints = NO;
    [self.shown setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.head addSubview:find];
    [self.head addSubview:self.shown];

    self.table = [NSTableView new];
    self.table.style = NSTableViewStyleInset;
    self.table.rowHeight = 36;
    self.table.usesAlternatingRowBackgroundColors = NO;
    self.table.selectionHighlightStyle = NSTableViewSelectionHighlightStyleNone;
    self.table.columnAutoresizingStyle = NSTableViewFirstColumnOnlyAutoresizingStyle;
    self.table.allowsColumnReordering = NO;
    self.table.backgroundColor = NSColor.clearColor;
    self.table.gridStyleMask = NSTableViewSolidHorizontalGridLineMask;
    self.table.dataSource = self;
    self.table.delegate = self;
    NSTableColumn *only = [[NSTableColumn alloc] initWithIdentifier:@"row"];
    only.minWidth = 300;
    [self.table addTableColumn:only];
    self.table.headerView = nil;
    self.grid = [BloodcastScroll new];
    self.grid.documentView = self.table;
    self.grid.hasVerticalScroller = YES;
    self.grid.autohidesScrollers = YES;
    self.grid.drawsBackground = NO;
    self.grid.translatesAutoresizingMaskIntoConstraints = NO;

    self.none = label(@"", 13, TYPE_TEXT, NSColor.secondaryLabelColor);
    self.none.hidden = YES;

    // What came of the last change floats over the page, so that nothing under the pointer moves.
    self.note_box = [BloodcastNote new];
    NSVisualEffectView *back = (NSVisualEffectView *)self.note_box;
    back.material = NSVisualEffectMaterialHUDWindow;
    back.blendingMode = NSVisualEffectBlendingModeWithinWindow;
    back.state = NSVisualEffectStateActive;
    back.wantsLayer = YES;
    back.layer.cornerRadius = 15;
    back.layer.masksToBounds = YES;
    back.translatesAutoresizingMaskIntoConstraints = NO;
    back.hidden = YES;
    // A warning says what to do about it, which can take two lines.
    self.note = paragraph(@"", 12, NSColor.labelColor);
    [back addSubview:self.note];

    for (NSView *x in @[fade, self.name, self.head, self.grid, self.none, back]) [v addSubview:x];
    NSLayoutGuide *safe = v.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [fade.topAnchor constraintEqualToAnchor:v.topAnchor], [fade.bottomAnchor constraintEqualToAnchor:v.bottomAnchor],
        [fade.leadingAnchor constraintEqualToAnchor:v.leadingAnchor], [fade.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [self.scroll.topAnchor constraintEqualToAnchor:fade.topAnchor], [self.scroll.bottomAnchor constraintEqualToAnchor:fade.bottomAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:fade.leadingAnchor], [self.scroll.trailingAnchor constraintEqualToAnchor:fade.trailingAnchor],
        [self.name.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:kMargin + kWays],
        [self.name.centerYAnchor constraintEqualToAnchor:v.topAnchor constant:kTop / 2],
        [self.head.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [self.head.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:kMargin],
        [self.head.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-kMargin],
        [self.head.heightAnchor constraintEqualToConstant:40],
        [find.leadingAnchor constraintEqualToAnchor:self.head.leadingAnchor],
        [find.centerYAnchor constraintEqualToAnchor:self.head.centerYAnchor],
        [self.shown.leadingAnchor constraintEqualToAnchor:find.trailingAnchor constant:10],
        [self.shown.trailingAnchor constraintEqualToAnchor:self.head.trailingAnchor],
        [self.shown.centerYAnchor constraintEqualToAnchor:self.head.centerYAnchor],
        [self.grid.topAnchor constraintEqualToAnchor:self.head.bottomAnchor constant:4],
        [self.grid.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:kMargin - 10],
        [self.grid.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-(kMargin - 10)],
        [self.grid.bottomAnchor constraintEqualToAnchor:v.bottomAnchor],
        [back.centerXAnchor constraintEqualToAnchor:v.centerXAnchor],
        [back.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-16],
        [self.none.centerXAnchor constraintEqualToAnchor:self.grid.centerXAnchor],
        [self.none.topAnchor constraintEqualToAnchor:self.grid.topAnchor constant:90],
        [self.none.widthAnchor constraintLessThanOrEqualToAnchor:self.grid.widthAnchor constant:-2 * kMargin],
        [back.widthAnchor constraintLessThanOrEqualToAnchor:v.widthAnchor constant:-40],
        [self.note.leadingAnchor constraintEqualToAnchor:back.leadingAnchor constant:14],
        [self.note.trailingAnchor constraintEqualToAnchor:back.trailingAnchor constant:-14],
        [self.note.topAnchor constraintEqualToAnchor:back.topAnchor constant:7],
        [self.note.bottomAnchor constraintEqualToAnchor:back.bottomAnchor constant:-7],
    ]];
    return v;
}

#pragma mark Toolbar

- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)bar { (void)bar; return @[@"room", @"ways"]; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)bar { return [self toolbarDefaultItemIdentifiers:bar]; }
- (NSToolbarItem *)toolbar:(NSToolbar *)bar itemForItemIdentifier:(NSToolbarItemIdentifier)name willBeInsertedIntoToolbar:(BOOL)now {
    (void)bar; (void)now;
    if ([name isEqualToString:@"room"]) {
        // Up to where the page starts.
        NSToolbarItem *room = [[NSToolbarItem alloc] initWithItemIdentifier:name];
        room.view = [NSView new];
        self.room = [room.view.widthAnchor constraintEqualToConstant:kRoom];
        self.room.active = YES;
        [room.view.heightAnchor constraintEqualToConstant:1].active = YES;
        if (@available(macOS 26.0, *)) room.bordered = NO;
        return room;
    }
    if (![name isEqualToString:@"ways"]) return nil;
    NSImage *back = [NSImage imageWithSystemSymbolName:@"chevron.backward" accessibilityDescription:nil], *on = [NSImage imageWithSystemSymbolName:@"chevron.forward" accessibilityDescription:nil];
    // macOS makes them as wide as the names they begin with, which nobody sees. So they begin with the same in every language.
    self.ways = [NSToolbarItemGroup groupWithItemIdentifier:name images:@[back, on] selectionMode:NSToolbarItemGroupSelectionModeMomentary labels:@[@"Back", @"Forward"] target:self action:@selector(go:)];
    self.ways.autovalidates = NO;
    for (NSToolbarItem *i in self.ways.subitems) i.autovalidates = NO;
    [self name_ways];
    return self.ways;
}
- (void)name_ways {
    NSArray<NSToolbarItem *> *ways = self.ways.subitems;
    if (ways.count == 2) for (NSUInteger i = 0; i < 2; i++) ways[i].label = ways[i].image.accessibilityDescription = i ? W(@"Forward") : W(@"Back");
}
- (void)go:(NSToolbarItemGroup *)ways { if (g_editor) { [g_editor leave:nil]; return; } tell(ways.selectedIndex == 0 ? @"back" : @"forward", @""); }

#pragma mark What the user does

- (void)flip:(NSSwitch *)s { tell(s.identifier, s.state == NSControlStateValueOn ? @"1" : @"0"); }
- (void)push:(NSButton *)b {
    NSString *path = self.files[b.identifier];
    if (!path.length) { tell(b.identifier, @""); return; }
    if (g_editor) return;
    g_editor = [BloodcastEditor new];
    [g_editor open:b path:path title:self.titles[b.identifier] help:W(@"A name, Tab, url, shell or app, Tab, and what to open or run")];
    [g_editor found:self.problems];
}
// The glass follows while it moves, and where it was left is kept.
- (void)see:(NSSlider *)s {
    const int64_t much = lround(s.doubleValue);
    bloodcast_see_through(much);
    if (NSApp.currentEvent.type != NSEventTypeLeftMouseDragged && NSApp.currentEvent.type != NSEventTypeLeftMouseDown) tell(s.identifier, @(much).stringValue);
}
- (void)choose:(NSPopUpButton *)p { tell(p.identifier, p.selectedItem.representedObject ?: @""); }
- (void)narrow:(NSPopUpButton *)p { tell(@"shown", @(p.indexOfSelectedItem).stringValue); }
- (void)controlTextDidChange:(NSNotification *)n {
    if ([[n.object superview] isKindOfClass:BloodcastWell.class]) [(BloodcastWell *)[n.object superview] typed];
    if (n.object == self.find) tell(@"find", self.find.stringValue);
    if (n.object == self.find_target) tell(@"find_target", self.find_target.stringValue);
}
- (void)controlTextDidEndEditing:(NSNotification *)n {
    NSTextField *f = n.object;
    if (![f.identifier hasPrefix:@"alias:"]) return;
    NSString *target = [f.identifier substringFromIndex:6], *was = [self row_of:target][6];
    if (was && ![was isEqualToString:f.stringValue]) tell(f.identifier, f.stringValue);
    if ([n.userInfo[@"NSTextMovement"] integerValue] == NSTextMovementReturn) [self.window makeFirstResponder:self.table];
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([self.opened isEqualToString:target] && ![self bind_of:target].alias.currentEditor) [self close_opened];
        [self hint:target];
    });
}
- (BOOL)control:(NSControl *)c textView:(NSTextView *)t doCommandBySelector:(SEL)what {
    (void)t;
    if (what == @selector(cancelOperation:)) {
        // The first Esc empties a field or drops an edit, the next one closes the window.
        if ([c.identifier hasPrefix:@"alias:"]) { [c abortEditing]; [self.window makeFirstResponder:self.table]; [self close_opened]; [self hint:nil]; return YES; }
        if (!c.stringValue.length) { [self step_out]; return YES; }
        [(BloodcastWell *)c.superview empty:nil];
        return YES;
    }
    // Down leaves the search for the pages.
    if (c == self.find && what == @selector(moveDown:)) { [self.window makeFirstResponder:self.side]; return YES; }
    return NO;
}
- (BOOL)windowShouldClose:(NSWindow *)w {
    if (g_editor) { [g_editor leave:g_editor.asks == AskNothing ? ^{ [w performClose:nil]; } : nil]; return NO; }
    [w makeFirstResponder:nil];
    tell(@"close", @"");
    return NO;
}
- (void)windowDidResignKey:(NSNotification *)n { (void)n; [g_menu fold]; [(BloodcastSettingsWindow *)self.window mark]; if (self.recording.length) tell(@"lost", @""); }
- (void)windowDidBecomeKey:(NSNotification *)n { (void)n; [(BloodcastSettingsWindow *)self.window mark]; [g_editor look]; tell(@"look", @""); }

#pragma mark Tables

- (NSArray<NSString *> *)row_of:(NSString *)target {
    for (NSArray<NSString *> *r in self.rows) if ([field(r, 1) isEqualToString:target]) return r;
    return nil;
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return (NSInteger)(t == self.side ? self.sides.count : self.rows.count); }
- (BOOL)tableView:(NSTableView *)t shouldSelectRow:(NSInteger)row { return t == self.side && [self is_page:row]; }
- (BOOL)is_page:(NSInteger)row { return row >= 0 && [field(self.sides[(NSUInteger)row], 0) isEqualToString:@"S"]; }
- (CGFloat)tableView:(NSTableView *)t heightOfRow:(NSInteger)row {
    if (t != self.side) return t.rowHeight;
    return [self is_page:row] ? kRowH : field(self.sides[(NSUInteger)row], 1).length ? 30 : 10;
}
- (void)tableViewSelectionDidChange:(NSNotification *)n {
    if (n.object != self.side || self.filling || ![self is_page:self.side.selectedRow]) return;
    tell([NSString stringWithFormat:@"page:%lu", (unsigned long)[self.pages indexOfObjectIdenticalTo:self.sides[(NSUInteger)self.side.selectedRow]]], @"");
}

- (NSView *)side_cell:(NSArray<NSString *> *)p {
    NSTableCellView *c = [NSTableCellView new];
    BOOL page = [field(p, 0) isEqualToString:@"S"];
    NSTextField *t = label(field(p, 1), page ? 13 : 11, page ? TYPE_TEXT : TYPE_LABEL, page ? NSColor.labelColor : NSColor.secondaryLabelColor);
    [c addSubview:t];
    c.textField = t;
    if (!page) {
        [NSLayoutConstraint activateConstraints:@[[t.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:8], [t.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-5]]];
        return c;
    }
    // A white sign on a tile of its own color, as in System Settings. It is as far from the pill's end as from its sides.
    NSView *tile = [NSView new];
    tile.wantsLayer = YES;
    tile.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *paint = [CAGradientLayer layer];
    NSInteger rgb = field(p, 3).integerValue;
    NSColor *base = [NSColor colorWithSRGBRed:(rgb >> 16 & 255) / 255.0 green:(rgb >> 8 & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1];
    paint.colors = @[(id)base.CGColor, (id)[base blendedColorWithFraction:0.22 ofColor:NSColor.whiteColor].CGColor];
    paint.frame = CGRectMake(0, 0, 22, 22);
    paint.cornerRadius = 11;
    [tile.layer addSublayer:paint];
    NSImageView *i = [NSImageView new];
    i.translatesAutoresizingMaskIntoConstraints = NO;
    i.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightSemibold];
    i.image = [NSImage imageWithSystemSymbolName:field(p, 2) accessibilityDescription:nil];
    i.contentTintColor = NSColor.whiteColor;
    // The name beside it says all there is to say, and macOS would read the sign for Files as "move". What is read is the cell.
    i.accessibilityElement = i.cell.accessibilityElement = NO;
    [c addSubview:tile];
    [c addSubview:i];
    [NSLayoutConstraint activateConstraints:@[
        [tile.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:5], [tile.centerYAnchor constraintEqualToAnchor:c.centerYAnchor],
        [tile.widthAnchor constraintEqualToConstant:22], [tile.heightAnchor constraintEqualToConstant:22],
        [i.centerXAnchor constraintEqualToAnchor:tile.centerXAnchor], [i.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
        [t.leadingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:9], [t.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-8], [t.centerYAnchor constraintEqualToAnchor:c.centerYAnchor],
    ]];
    return c;
}

- (void)picture:(BloodcastBind *)c of:(NSArray<NSString *> *)r {
    NSString *icon = field(r, 5);
    if (icon.length && [c.objectValue isEqual:icon]) return;
    if ([icon hasPrefix:@"/"]) {
        __weak BloodcastBind *cell = c;
        c.objectValue = icon;
        c.imageView.image = nil;
        bloodcast_file_icon(icon, 24, self.table.window.backingScaleFactor ?: 2.0, ^(NSImage *i) { if ([cell.objectValue isEqual:icon]) cell.imageView.image = i; });
    } else {
        c.objectValue = icon;
        NSImage *mark = icon.length ? bloodcast_icon_named(icon) : nil;
        mark.template = YES;
        mark.size = NSMakeSize(16, 16);
        c.imageView.image = mark;
    }
}

- (NSView *)bind_cell:(NSArray<NSString *> *)r {
    // One made in another language has the letters of that.
    NSString *kind = [NSString stringWithFormat:@"row%u", self.worded];
    BloodcastBind *c = [self.table makeViewWithIdentifier:kind owner:nil];
    if (!c) {
        c = [[BloodcastBind alloc] initWithFrame:NSZeroRect];
        c.identifier = kind;
        c.alias.delegate = self;
        __weak BloodcastBind *cell = c;
        __weak BloodcastSettings *me = self;
        c.alias.begin = ^{ me.opened = cell.target; [cell slide:YES jump:NO]; [me hint:cell.target]; };
    }
    [self fill_bind:c with:r];
    return c;
}
- (void)fill_bind:(BloodcastBind *)c with:(NSArray<NSString *> *)r {
    NSString *target = field(r, 1);
    BOOL other = ![c.target isEqualToString:target];
    if (other) c.keys.recording = NO;
    c.target = c.keys.target_ = target;
    BOOL on = [self.recording isEqualToString:[@"1" stringByAppendingString:target]];
    [c.keys show:field(r, 7) recording:on name:field(r, 2)];
    c.keys.accessibilityHelp = field(r, 3);
    c.alias.accessibilityLabel = [W(@"Alias for {1}") stringByReplacingOccurrencesOfString:@"{1}" withString:field(r, 2)];
    // What is being typed stays as it is.
    if (other || !c.alias.currentEditor) {
        c.alias.identifier = [@"alias:" stringByAppendingString:target];
        c.alias.stringValue = field(r, 6);
    }
    c.name.stringValue = field(r, 2);
    [self picture:c of:r];
    [c slide:on || [self.opened isEqualToString:target] jump:other];
    [self tell_kind:c of:r];
}

- (BloodcastBind *)bind_of:(NSString *)target {
    for (NSUInteger i = 0; target.length && i < self.rows.count; i++)
        if ([field(self.rows[i], 1) isEqualToString:target]) return [self.table viewAtColumn:0 row:(NSInteger)i makeIfNecessary:NO];
    return nil;
}
// What the row says below its name: what to do while it is changed, or else what it is.
- (void)hint:(NSString *)target {
    [self.table enumerateAvailableRowViewsUsingBlock:^(NSTableRowView *view, NSInteger row) {
        NSArray<NSString *> *r = self.rows[(NSUInteger)row];
        if (!target || [field(r, 1) isEqualToString:target]) [self tell_kind:[view viewAtColumn:0] of:r];
    }];
}
- (void)tell_kind:(BloodcastBind *)c of:(NSArray<NSString *> *)r {
    BOOL bad = [field(r, 4) isEqualToString:@"1"], on = [self.recording isEqualToString:[@"1" stringByAppendingString:field(r, 1)]];
    BOOL types = !on && c.alias.currentEditor;
    NSTextField *kind = c.kind;
    kind.stringValue = on ? field(r, 7).length ? W(@"Press new keys or Delete") : W(@"Press the new keys") : types ? W(@"Type it, then Return") : field(r, 3);
    kind.textColor = bad && !on && !types ? NSColor.systemRedColor : NSColor.secondaryLabelColor;
}
// Closes the pill of the row that was changed last.
- (void)close_opened {
    BloodcastBind *c = [self bind_of:self.opened];
    self.opened = nil;
    [c slide:NO jump:NO];
}
// After a recording: with new keys the pill waits for a moment, in case an alias is wanted too.
- (void)recorded:(NSString *)was {
    if ([self.opened isEqualToString:was] && [self bind_of:was].alias.currentEditor) return;
    NSUInteger i = [self.rows indexOfObjectPassingTest:^BOOL(NSArray<NSString *> *r, NSUInteger n, BOOL *stop) { (void)n; (void)stop; return [field(r, 1) isEqualToString:was]; }];
    BOOL changed = i != NSNotFound && field(self.rows[i], 7).length && ![field(self.rows[i], 7) isEqualToString:self.keys_before];
    self.opened = was;
    if (!changed) { [self close_opened]; return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (g_settings == self && !self.recording.length && [self.opened isEqualToString:was] && ![self bind_of:was].alias.currentEditor) [self close_opened];
    });
}

- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)col row:(NSInteger)row {
    if (t == self.side) return [self side_cell:self.sides[(NSUInteger)row]];
    NSArray<NSString *> *r = self.rows[(NSUInteger)row];
    return [self bind_cell:r];
}

- (void)fill_table:(NSArray<NSArray<NSString *> *> *)rows {
    // Without any from before, those in the table may be of another language.
    BOOL same = self.rows && rows.count == self.rows.count;
    for (NSUInteger i = 0; same && i < rows.count; i++) same = [field(rows[i], 1) isEqualToString:field(self.rows[i], 1)];
    self.rows = rows;
    if (!same) { [self.table reloadData]; return; }
    [self.table enumerateAvailableRowViewsUsingBlock:^(NSTableRowView *view, NSInteger row) {
        NSArray<NSString *> *r = self.rows[(NSUInteger)row];
        [self fill_bind:[view viewAtColumn:0] with:r];
    }];
}

#pragma mark Rows

- (NSView *)control:(NSArray<NSString *> *)c name:(NSString *)name large:(BOOL)large {
    NSString *kind = field(c, 1), *key = field(c, 2);
    NSControl *made;
    if ([kind isEqualToString:@"switch"]) {
        NSSwitch *s = [NSSwitch new];
        s.controlSize = NSControlSizeSmall;
        s.target = self;
        s.action = @selector(flip:);
        s.accessibilityLabel = name;
        made = s;
    } else if ([kind isEqualToString:@"choose"]) {
        NSPopUpButton *p = [[BloodcastPopup alloc] initWithFrame:NSZeroRect pullsDown:NO];
        for (NSUInteger i = 4; i + 1 < c.count; i += 2) {
            [p addItemWithTitle:c[i + 1]];
            p.lastItem.representedObject = c[i];
        }
        p.target = self;
        p.action = @selector(choose:);
        p.accessibilityLabel = name;
        p.lineBreakMode = NSLineBreakByTruncatingTail;
        [p.widthAnchor constraintLessThanOrEqualToConstant:kButtonWidest].active = YES;
        // The page may be made anew while a menu goes back into its button.
        if (g_menu && [g_menu.owner.identifier isEqualToString:key]) { p.alphaValue = 0; g_menu.owner = (BloodcastPopup *)p; g_menu.sheet.accessibilityParent = p; }
        made = p;
    } else if ([kind isEqualToString:@"slide"]) {
        NSSlider *s = [NSSlider sliderWithValue:0 minValue:0 maxValue:100 target:self action:@selector(see:)];
        s.controlSize = NSControlSizeSmall;
        s.accessibilityLabel = name;
        [s.widthAnchor constraintEqualToConstant:170].active = YES;
        made = s;
    } else if ([kind isEqualToString:@"keys"]) {
        BloodcastKeys *k = [[(large ? BloodcastLargeKeys.class : BloodcastKeys.class) alloc] initWithTarget:key];
        if (!large) [k.widthAnchor constraintGreaterThanOrEqualToConstant:84].active = YES;
        made = k;
    } else {
        NSButton *b = [NSButton buttonWithTitle:@"" target:self action:@selector(push:)];
        made = b;
    }
    made.identifier = key;
    if (![kind isEqualToString:@"switch"]) made.font = bloodcast_font(13, TYPE_TEXT);
    made.focusRingType = NSFocusRingTypeNone;
    made.translatesAutoresizingMaskIntoConstraints = NO;
    [made setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    // A long choice is cut before the button gets wider than it may.
    [made setContentCompressionResistancePriority:[kind isEqualToString:@"choose"] ? NSLayoutPriorityRequired - 1 : NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.controls[[NSString stringWithFormat:@"%@:%@", kind, key]] = made;
    return made;
}

- (NSView *)plus:(NSArray<NSString *> *)c {
    BloodcastPlus *b = [BloodcastPlus buttonWithImage:[NSImage imageWithSystemSymbolName:@"plus" accessibilityDescription:nil] target:self action:@selector(push:)];
    b.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightSemibold];
    b.bezelStyle = NSBezelStyleCircular;
    b.controlSize = NSControlSizeLarge;
    b.identifier = field(c, 2);
    b.focusRingType = NSFocusRingTypeNone;
    b.toolTip = b.accessibilityLabel = field(c, 3);
    b.translatesAutoresizingMaskIntoConstraints = NO;
    self.controls[[@"push:" stringByAppendingString:field(c, 2)]] = b;
    return b;
}

- (void)fill_control:(NSArray<NSString *> *)c name:(NSString *)name help:(NSString *)help {
    NSString *kind = field(c, 1), *key = field(c, 2);
    if ([self.controls[[NSString stringWithFormat:@"%@:%@", kind, key]] isKindOfClass:BloodcastPlus.class]) return;
    NSView *v = self.controls[[NSString stringWithFormat:@"%@:%@", kind, key]];
    v.accessibilityHelp = help;
    if ([kind isEqualToString:@"switch"]) {
        NSControlStateValue on = [field(c, 3) isEqualToString:@"1"] ? NSControlStateValueOn : NSControlStateValueOff;
        // On a page that just came nothing slides.
        NSSwitch *s = (NSSwitch *)v;
        if (s.state != on) { if (self.fresh) s.state = on; else s.animator.state = on; }
    } else if ([kind isEqualToString:@"choose"]) {
        NSPopUpButton *p = (NSPopUpButton *)v;
        [p selectItemAtIndex:[p indexOfItemWithRepresentedObject:field(c, 3)]];
    } else if ([kind isEqualToString:@"slide"]) {
        ((NSSlider *)v).doubleValue = field(c, 3).doubleValue;
    } else if ([kind isEqualToString:@"keys"]) {
        [(BloodcastKeys *)v show:field(c, 3) recording:[self.recording isEqualToString:[@"1" stringByAppendingString:key]] name:name];
    } else {
        NSButton *b = (NSButton *)v;
        b.title = field(c, 3);
        self.files[key] = field(c, 5);
        self.titles[key] = name;
        // Several rows have a button of the same name.
        b.accessibilityLabel = name.length ? [NSString stringWithFormat:@"%@, %@", b.title, name] : b.title;
        BOOL asks = [field(c, 4) isEqualToString:@"1"];
        if (asks && !b.hasDestructiveAction) announce(self.window, b.title);
        b.hasDestructiveAction = asks;
        if (asks)
            b.attributedTitle = [[NSAttributedString alloc] initWithString:b.title attributes:@{NSForegroundColorAttributeName: NSColor.systemRedColor, NSFontAttributeName: b.font}];
    }
}

- (NSView *)row:(NSArray<NSString *> *)r controls:(NSArray<NSArray<NSString *> *> *)controls {
    NSView *row = [NSView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    NSTextField *title = paragraph(field(r, 2), 13, NSColor.labelColor);
    NSMutableArray<NSView *> *words = [NSMutableArray arrayWithObject:title];
    if (field(r, 3).length) {
        NSTextField *sub = paragraph(field(r, 3), 11, NSColor.secondaryLabelColor);
        self.subs[field(r, 1)] = sub;
        [words addObject:sub];
    } else {
        self.subs[field(r, 1)] = title;
    }
    NSStackView *left = [NSStackView stackViewWithViews:words];
    left.orientation = NSUserInterfaceLayoutOrientationVertical;
    left.alignment = NSLayoutAttributeLeading;
    left.spacing = 2;
    left.translatesAutoresizingMaskIntoConstraints = NO;
    NSMutableArray<NSView *> *ends = [NSMutableArray array];
    for (NSArray<NSString *> *c in controls) [ends addObject:[self control:c name:field(r, 2) large:NO]];
    NSStackView *right = [NSStackView stackViewWithViews:ends];
    right.spacing = 10;
    right.translatesAutoresizingMaskIntoConstraints = NO;
    [right setHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    [row addSubview:left];
    [row addSubview:right];
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:42],
        [left.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:kInset],
        [left.trailingAnchor constraintLessThanOrEqualToAnchor:right.leadingAnchor constant:-16],
        [left.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [left.topAnchor constraintGreaterThanOrEqualToAnchor:row.topAnchor constant:9],
        [left.bottomAnchor constraintLessThanOrEqualToAnchor:row.bottomAnchor constant:-9],
        [right.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-kInset],
        [right.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    return row;
}

// What a page is most about, large and in the middle: its control above its words.
- (NSView *)lead:(NSArray<NSString *> *)r controls:(NSArray<NSArray<NSString *> *> *)controls {
    NSView *box = [NSView new];
    NSTextField *title = label(field(r, 2), 15, TYPE_LABEL, NSColor.labelColor), *sub = paragraph(field(r, 3), 12, NSColor.secondaryLabelColor);
    sub.alignment = NSTextAlignmentCenter;
    self.subs[field(r, 1)] = sub;
    NSMutableArray<NSView *> *all = [NSMutableArray array];
    for (NSArray<NSString *> *c in controls) [all addObject:[self control:c name:field(r, 2) large:YES]];
    [all addObject:title];
    [all addObject:sub];
    NSStackView *s = [NSStackView stackViewWithViews:all];
    s.orientation = NSUserInterfaceLayoutOrientationVertical;
    s.alignment = NSLayoutAttributeCenterX;
    s.spacing = 4;
    if (controls.count) [s setCustomSpacing:20 afterView:all[controls.count - 1]];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:s];
    [NSLayoutConstraint activateConstraints:@[
        [s.topAnchor constraintEqualToAnchor:box.topAnchor constant:34], [s.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-22],
        [s.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:kInset], [s.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-kInset],
    ]];
    return box;
}

- (NSView *)about:(NSArray<NSString *> *)h {
    BloodcastMark *icon = [BloodcastMark buttonWithImage:[NSImage new] target:self action:@selector(turn:)];
    icon.bordered = NO;
    icon.imageScaling = NSImageScaleProportionallyUpOrDown;
    icon.focusRingType = NSFocusRingTypeNone;
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.wantsLayer = YES;
    [icon.widthAnchor constraintEqualToConstant:80].active = YES;
    [icon.heightAnchor constraintEqualToConstant:80].active = YES;
    [icon show];
    NSStackView *s = [NSStackView stackViewWithViews:@[icon, label(field(h, 1), 22, TYPE_LARGE, NSColor.labelColor), label(field(h, 2), 13, TYPE_TEXT, NSColor.secondaryLabelColor), label(field(h, 3), 11, TYPE_NOTE, NSColor.tertiaryLabelColor)]];
    s.orientation = NSUserInterfaceLayoutOrientationVertical;
    s.alignment = NSLayoutAttributeCenterX;
    s.spacing = 3;
    [s setCustomSpacing:8 afterView:icon];
    return s;
}
// Each click shows the icon in the next style of macOS. The app's own icon stays as it is.
- (void)turn:(BloodcastMark *)icon {
    icon.style = (icon.style ?: icon.present) % 4 + 1;
    if (!still()) {
        CATransition *to = [CATransition animation];
        to.type = kCATransitionFade;
        to.duration = 0.25;
        [icon.layer addAnimation:to forKey:@"style"];
    }
    [icon show];
    announce(self.window, icon.accessibilityValue);
}

// The page anew, when other rows are on it than before.
- (void)lay_out:(NSArray<NSArray<NSString *> *> *)lines {
    [self.controls removeAllObjects];
    [self.subs removeAllObjects];
    BloodcastPage *page = [BloodcastPage new];
    page.translatesAutoresizingMaskIntoConstraints = NO;
    NSStackView *all = [NSStackView new];
    all.orientation = NSUserInterfaceLayoutOrientationVertical;
    all.alignment = NSLayoutAttributeLeading;
    all.spacing = 20;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [page addSubview:all];
    NSStackView *card = nil;
    NSString *look = @"";
    for (NSUInteger i = 0; i < lines.count; i++) {
        NSArray<NSString *> *l = lines[i];
        NSString *kind = field(l, 0);
        NSView *add = nil;
        if ([kind isEqualToString:@"H"]) {
            add = [self about:l];
        } else if ([kind isEqualToString:@"E"]) {
            add = paragraph(field(l, 1), 13, NSColor.secondaryLabelColor);
        } else if ([kind isEqualToString:@"G"]) {
            look = field(l, 2);
            BloodcastCard *ground = [BloodcastCard with:FaceCard];
            card = [NSStackView new];
            card.orientation = NSUserInterfaceLayoutOrientationVertical;
            card.spacing = 0;
            card.translatesAutoresizingMaskIntoConstraints = NO;
            [ground addSubview:card];
            [NSLayoutConstraint activateConstraints:@[[card.topAnchor constraintEqualToAnchor:ground.topAnchor], [card.bottomAnchor constraintEqualToAnchor:ground.bottomAnchor], [card.leadingAnchor constraintEqualToAnchor:ground.leadingAnchor], [card.trailingAnchor constraintEqualToAnchor:ground.trailingAnchor]]];
            if (field(l, 1).length) {
                NSTextField *t = label(field(l, 1), 13, TYPE_LABEL, NSColor.labelColor);
                NSView *box = [NSView new];
                [box addSubview:t];
                [NSLayoutConstraint activateConstraints:@[[t.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:kInset], [t.topAnchor constraintEqualToAnchor:box.topAnchor], [t.bottomAnchor constraintEqualToAnchor:box.bottomAnchor]]];
                while (i + 1 < lines.count && [field(lines[i + 1], 0) isEqualToString:@"C"]) {
                    NSView *plus = [self plus:lines[++i]];
                    [box addSubview:plus];
                    [NSLayoutConstraint activateConstraints:@[[plus.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-kInset], [plus.centerYAnchor constraintEqualToAnchor:t.centerYAnchor]]];
                }
                [all addArrangedSubview:box];
                [box.widthAnchor constraintEqualToAnchor:all.widthAnchor].active = YES;
                [all setCustomSpacing:8 afterView:box];
            }
            if (!look.length) add = ground;
        } else if ([kind isEqualToString:@"F"]) {
            NSTextField *t = paragraph(field(l, 1), 11, NSColor.secondaryLabelColor);
            NSView *box = [NSView new];
            [box addSubview:t];
            [NSLayoutConstraint activateConstraints:@[[t.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:kInset], [t.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-kInset], [t.topAnchor constraintEqualToAnchor:box.topAnchor], [t.bottomAnchor constraintEqualToAnchor:box.bottomAnchor]]];
            [all setCustomSpacing:8 afterView:all.arrangedSubviews.lastObject];
            add = box;
        } else if ([kind isEqualToString:@"R"]) {
            NSMutableArray *controls = [NSMutableArray array];
            while (i + 1 < lines.count && [field(lines[i + 1], 0) isEqualToString:@"C"]) [controls addObject:lines[++i]];
            if ([look isEqualToString:@"lead"]) add = [self lead:l controls:controls];
            if (add) {
                [all addArrangedSubview:add];
                [add.widthAnchor constraintEqualToAnchor:all.widthAnchor].active = YES;
                continue;
            }
            if (card.arrangedSubviews.count) {
                NSBox *line = [NSBox new];
                line.boxType = NSBoxSeparator;
                [card addArrangedSubview:line];
                [line.widthAnchor constraintEqualToAnchor:card.widthAnchor constant:-2 * kInset].active = YES;
            }
            NSView *row = [self row:l controls:controls];
            [card addArrangedSubview:row];
            [row.widthAnchor constraintEqualToAnchor:card.widthAnchor].active = YES;
        }
        if (add) {
            [all addArrangedSubview:add];
            [add.widthAnchor constraintEqualToAnchor:all.widthAnchor].active = YES;
        }
    }
    self.scroll.documentView = page;
    NSClipView *clip = self.scroll.contentView;
    NSLayoutConstraint *wide = [all.widthAnchor constraintEqualToAnchor:page.widthAnchor constant:-2 * kMargin];
    wide.priority = NSLayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [page.leadingAnchor constraintEqualToAnchor:clip.leadingAnchor], [page.widthAnchor constraintEqualToAnchor:clip.widthAnchor], [page.topAnchor constraintEqualToAnchor:clip.topAnchor],
        [all.topAnchor constraintEqualToAnchor:page.topAnchor constant:8], [all.bottomAnchor constraintEqualToAnchor:page.bottomAnchor constant:-kMargin],
        [all.centerXAnchor constraintEqualToAnchor:page.centerXAnchor], [all.widthAnchor constraintLessThanOrEqualToConstant:kWidest], wide,
    ]];
}

// Takes the pill to a page, or away during a search. It glides, but not to where it first shows.
- (void)choose_side:(NSInteger)page {
    if (page < 0) { self.pill.hidden = YES; return; }
    [self.side layoutSubtreeIfNeeded];
    NSRect to = NSMakeRect(0, [self.side rectOfRow:page].origin.y + 1, kSide - kEdge - 16, kRowH);
    BOOL jump = self.pill.hidden || still();
    self.pill.hidden = NO;
    if (NSEqualRects(self.pill.frame, to)) return;
    if (jump) { self.pill.frame = to; return; }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) {
        c.duration = 0.28;
        c.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.9 :0.25 :1];
        self.pill.animator.frame = to;
    }];
}

// The end of the page can be scrolled up from under a note.
- (void)make_room {
    [self.note_box layoutSubtreeIfNeeded];
    CGFloat low = self.note_box.hidden ? 0 : self.note_box.fittingSize.height + 28;
    self.scroll.contentInsets = NSEdgeInsetsMake(kTop, 0, low, 0);
    self.grid.automaticallyAdjustsContentInsets = NO;
    self.grid.contentInsets = NSEdgeInsetsMake(0, 0, low, 0);
}
- (void)say:(NSString *)text bad:(BOOL)bad {
    if ([text isEqualToString:self.shown_note]) return;
    self.shown_note = text;
    self.note_box.hidden = !text.length;
    self.note.stringValue = text;
    self.note.textColor = bad ? NSColor.systemRedColor : NSColor.labelColor;
    [self make_room];
    if (!text.length) return;
    announce(self.window, text);
    if (bad) return;
    // Long enough to read. The same words said again start over.
    NSUInteger mine = ++self.notes;
    int64_t wait = MAX(3000, (int64_t)text.length * 70);
    __weak BloodcastSettings *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, wait * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ if (me.notes == mine && [me.shown_note isEqualToString:text]) { me.note_box.hidden = YES; [me make_room]; } });
}

// What stays in the window while its pages change, in the language there is now. All else is made again from what comes.
- (void)word {
    uint32_t turn;
    bloodcast_language(&turn);
    if (self.worded == turn + 1) return;
    self.worded = turn + 1;
    self.name.font = bloodcast_font(15, TYPE_LABEL);
    self.note.font = bloodcast_font(12, TYPE_TITLE);
    for (NSControl *c in @[self.none, self.find, self.find_target, self.shown]) c.font = bloodcast_font(13, TYPE_TEXT);
    self.find.placeholderString = W(@"Search");
    self.find.accessibilityLabel = W(@"Search settings");
    self.find_target.placeholderString = self.find_target.accessibilityLabel = W(@"Find an app, command or action");
    for (NSTextField *f in @[self.find, self.find_target]) ((BloodcastWell *)f.superview).wipe.accessibilityLabel = W(@"Clear");
    self.side.accessibilityLabel = W(@"Pages");
    self.shown.accessibilityLabel = W(@"Show");
    self.table.accessibilityLabel = W(@"Aliases and shortcuts");
    [self name_ways];
    [self.shown removeAllItems];
    self.pages = self.rows = nil;
    self.shape = nil;
}

- (void)show:(NSString *)text {
    if ([text isEqualToString:self.last]) return;
    self.last = text;
    [self word];
    NSMutableArray<NSArray<NSString *> *> *pages = [NSMutableArray array], *rows = [NSMutableArray array], *names = [NSMutableArray array], *body = [NSMutableArray array], *sides = [NSMutableArray array];
    NSMutableArray<NSString *> *problems = [NSMutableArray array];
    NSArray<NSString *> *w = @[];
    NSMutableString *shape = [NSMutableString string];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if (!line.length) continue;
        NSArray<NSString *> *l = [line componentsSeparatedByString:@"\t"];
        unichar kind = [line characterAtIndex:0];
        if (kind == 'W') w = l;
        else if (kind == 'S') { [pages addObject:l]; [sides addObject:l]; }
        else if (kind == 'T') [sides addObject:l];
        else if (kind == 'B') [rows addObject:l];
        else if (kind == 'N') [names addObject:l];
        else if (kind == 'P') [problems addObject:field(l, 1)];
        else {
            [body addObject:l];
            // A row that only says or shows something else keeps its controls, so that a switch can slide.
            if (kind == 'R') [shape appendFormat:@"R%@\t%d\n", field(l, 1), field(l, 3).length > 0];
            else if (kind == 'C') {
                [shape appendFormat:@"C%@\t%@", field(l, 1), field(l, 2)];
                if ([field(l, 1) isEqualToString:@"choose"]) for (NSUInteger i = 4; i < l.count; i += 2) [shape appendString:l[i]];
                [shape appendString:@"\n"];
            } else [shape appendFormat:@"%@\n", line];
        }
    }
    self.filling = YES;
    self.problems = problems;
    [g_editor found:problems];
    NSString *held_keys = [self.recording hasPrefix:@"1"] ? [self.recording substringFromIndex:1] : @"";
    self.recording = field(w, 7);
    NSString *now_keys = [self.recording hasPrefix:@"1"] ? [self.recording substringFromIndex:1] : @"";
    if (now_keys.length && ![now_keys isEqualToString:held_keys]) {
        if (self.opened.length) [self close_opened];
        for (NSArray<NSString *> *r in rows) if ([field(r, 1) isEqualToString:now_keys]) self.keys_before = field(r, 7);
    }
    if (![pages isEqualToArray:self.pages]) { self.pages = pages; self.sides = sides; [self.side reloadData]; }
    BOOL searching = [field(w, 4) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length > 0;
    NSUInteger at = (NSUInteger)field(w, 1).integerValue;
    NSInteger page = searching || at >= self.pages.count ? -1 : (NSInteger)[self.sides indexOfObjectIdenticalTo:self.pages[at]];
    if (page < 0) [self.side deselectAll:nil];
    else if (self.side.selectedRow != page) [self.side selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)page] byExtendingSelection:NO];
    [self choose_side:page];
    if (![self.find.stringValue isEqualToString:field(w, 4)]) self.find.stringValue = field(w, 4);
    [(BloodcastWell *)self.find.superview typed];
    self.window.title = self.name.stringValue = field(w, 8);
    NSArray<NSToolbarItem *> *ways = self.ways.subitems;
    if (ways.count == 2) { ways[0].enabled = [field(w, 5) isEqualToString:@"1"]; ways[1].enabled = [field(w, 6) isEqualToString:@"1"]; }

    BOOL table = [field(w, 9) isEqualToString:@"1"];
    self.scroll.hidden = table;
    self.grid.hidden = self.head.hidden = !table;
    self.none.hidden = !table || rows.count;
    if (table) {
        if ((NSUInteger)self.shown.numberOfItems != names.count) { [self.shown removeAllItems]; for (NSArray<NSString *> *n in names) [self.shown addItemWithTitle:field(n, 1)]; }
        [self.shown selectItemAtIndex:field(w, 11).integerValue];
        if (![self.find_target.stringValue isEqualToString:field(w, 10)]) self.find_target.stringValue = field(w, 10);
        [(BloodcastWell *)self.find_target.superview typed];
        // The keys just recorded keep their pill for now.
        if (held_keys.length && ![held_keys isEqualToString:now_keys]) self.opened = held_keys;
        [self fill_table:rows];
        if (held_keys.length && ![held_keys isEqualToString:now_keys]) [self recorded:held_keys];
        self.none.stringValue = field(body.firstObject, 1);
        self.shape = nil;
    } else {
        NSString *where = searching ? @"find" : field(w, 1);
        BOOL moved = ![where isEqualToString:self.where];
        NSString *held = nil;
        if (![shape isEqualToString:self.shape]) {
            NSClipView *clip = self.scroll.contentView;
            NSPoint at = clip.bounds.origin;
            NSResponder *had = self.window.firstResponder;
            for (NSString *key in self.controls) if (self.controls[key] == had) held = key;
            [self lay_out:body];
            self.shape = shape;
            self.fresh = YES;
            [self.scroll layoutSubtreeIfNeeded];
            [clip scrollToPoint:moved ? NSMakePoint(0, -clip.contentInsets.top) : at];
            [self.scroll reflectScrolledClipView:clip];
        }
        NSString *name = @"", *help = @"";
        for (NSArray<NSString *> *l in body) {
            if ([field(l, 0) isEqualToString:@"R"]) {
                name = field(l, 2);
                help = field(l, 3);
                NSTextField *sub = self.subs[field(l, 1)];
                sub.stringValue = field(l, 3).length ? field(l, 3) : name;
                sub.textColor = [field(l, 4) isEqualToString:@"1"] ? NSColor.systemRedColor : field(l, 3).length ? NSColor.secondaryLabelColor : NSColor.labelColor;
            } else if ([field(l, 0) isEqualToString:@"C"]) [self fill_control:l name:name help:help];
        }
        self.fresh = NO;
        if (moved && self.where && !still()) {
            CABasicAnimation *in = [CABasicAnimation animationWithKeyPath:@"opacity"];
            in.fromValue = @0;
            in.duration = 0.2;
            [self.scroll.layer addAnimation:in forKey:@"in"];
        }
        // The keyboard stays on the control that brought other rows, such as the switch of the history.
        if (held && !moved && self.controls[held]) [self.window makeFirstResponder:self.controls[held]];
        self.where = where;
    }
    [self say:field(w, 2) bad:[field(w, 3) isEqualToString:@"1"]];
    self.filling = NO;
}

// Shows the window in front of every other app's and gives it the keyboard and the menu bar. The palette went
// just before, which hands the front to another app, and Bloodcast is turning from an app without a menu bar into
// one with it. Either can finish late and put the window behind others, so this goes on until all is as it should
// be, for a second at most, or until the palette opens again: that one goes in front, and hides when it is pushed away.
- (void)come_forward:(int)tries { bloodcast_come_forward(self.window, tries); }
@end

NSWindow *bloodcast_settings_window(void) { return g_settings.window; }
void bloodcast_settings_shade(void) { g_settings.shade.needsLayout = YES; }

#pragma mark From the palette and back

@implementation BloodcastSettings (Flow)
// The glass takes on the size and the shade of the other window. The sidebar comes in from the left and the page from
// below while there is room for them.
- (void)flow_to:(CGFloat)g {
    NSRect a = self.flow_from, b = self.flow_to;
    NSRect now = NSMakeRect(a.origin.x + (b.origin.x - a.origin.x) * g, a.origin.y + (b.origin.y - a.origin.y) * g, a.size.width + (b.size.width - a.size.width) * g, a.size.height + (b.size.height - a.size.height) * g);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.shade.night = 1 - ramp(g, 0, 0.9);
    // On the way in they show from the first step on, as nothing else does then.
    BOOL in = self.flow.goal > 0;
    self.left.alphaValue = in ? ramp(g, 0, 0.5) : ramp(g, 0.1, 0.7);
    self.right.alphaValue = in ? ramp(g, 0, 0.7) : ramp(g, 0.3, 0.95);
    self.left_at.constant = -36 * (1 - g);
    self.right_at.constant = 18 * (1 - g);
    [self.window standardWindowButton:NSWindowCloseButton].superview.superview.alphaValue = in ? ramp(g, 0, 0.7) : ramp(g, 0.3, 0.95);
    if (self.appears) self.window.alphaValue = ramp(g, 0, 0.45);
    [self.window setFrame:now display:YES];
    [CATransaction commit];
}
- (void)flow:(CGFloat)goal {
    if (!self.flow) {
        __weak BloodcastSettings *s = self;
        self.flow = [BloodcastSpring on:self.window.contentView draw:^{
            [s flow_to:s.flow.grown];
            // Less than a point is left, so the palette can come, and nobody looks at an empty glass.
            if (s.flow.goal == 0 && s.flow.grown < 0.015 && !s.handed) { s.handed = YES; g_flow = 2; bloodcast_wake_loop(); }
        } done:^{
            if (s.flow.goal > 0) { s.window.alphaValue = 1; s.appears = NO; }
        }];
        // One that only goes is there in full.
        self.flow.grown = goal > 0 ? 0 : 1;
    }
    self.handed = NO;
    [self.flow go:goal];
}
// Esc goes back to the search that this window came from, and otherwise closes it.
- (void)step_out {
    if (!self.came || self.window.miniaturized) { [self.window performClose:nil]; return; }
    [g_menu fold];
    [self.window makeFirstResponder:nil];
    g_flow = 1;
    bloodcast_wake_loop();
}
@end

static void palette_words(CGFloat to, CFTimeInterval lasts) {
    for (NSView *v in bloodcast_palette_window().contentView.subviews) {
        if (to >= 1) { [v.layer removeAnimationForKey:@"flow"]; continue; }
        // The shade stays: it is what the other window begins with.
        if (![v.layer isKindOfClass:CAMetalLayer.class] && ![v.className isEqualToString:@"BloodcastGlass"] && ![v.className isEqualToString:@"BloodcastScreen"]) continue;
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
        a.toValue = @(to);
        a.duration = lasts;
        a.fillMode = kCAFillModeForwards;
        a.removedOnCompletion = NO;
        a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [v.layer addAnimation:a forKey:@"flow"];
    }
}

// The palette is about to turn into Settings. Returns 0 when it is not on screen, and has to be hidden in the usual way.
uint64_t bloodcast_flow_start(void) {
    NSWindow *p = bloodcast_palette_window();
    // A window in the Dock comes out of there by itself.
    if (!p.visible || !p.onActiveSpace || g_settings.window.miniaturized) return 0;
    g_flowing = YES;
    p.ignoresMouseEvents = YES;
    return 1;
}

// Puts everything about the palette back as it was. To be called before it shows again.
void bloodcast_flow_reset(void) {
    NSWindow *p = bloodcast_palette_window();
    g_flowing = NO;
    palette_words(1, 0);
    p.alphaValue = 1;
    p.ignoresMouseEvents = NO;
}

// Settings has been told where the palette is going to be, and goes there.
void bloodcast_flow_back(void) {
    BloodcastSettings *s = g_settings;
    g_flow = 0;
    if (!s) return;
    if (!s.flow.beat) { s.flow_to = s.window.frame; s.flow.grown = 1; }
    s.flow_from = bloodcast_palette_panel();
    if (still()) {
        // The palette comes at once, and this window fades behind it when it closes.
        s.handed = YES;
        g_flow = 2;
        bloodcast_wake_loop();
        return;
    }
    [s flow:0];
}

bool bloodcast_flow_done(void) { return g_settings.handed; }

// 1 once, when Esc asks for the way back to the palette, and 2 once, when Settings has its place and can go.
uint64_t bloodcast_flow_state(void) {
    uint64_t was = g_flow;
    g_flow = 0;
    return was;
}

// macOS goes to the desktop that an app's windows are on when the app comes forward. So when Settings is on another
// one than the palette is about to open on, such as behind a full-screen app, it steps aside until the palette is gone.
static NSHashTable<NSWindow *> *g_aside;

void bloodcast_settings_aside(void) {
    if (!g_aside) g_aside = [NSHashTable weakObjectsHashTable];
    NSWindow *w = g_settings.window;
    if (!w.visible || w.onActiveSpace) return;
    [g_aside addObject:w];
    [w orderOut:nil];
}

// Once the app from before is in front again, or macOS would still go to that desktop.
void bloodcast_settings_back(void) {
    if (!g_aside.anyObject) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        // The palette may be open again, and hides again later.
        if (bloodcast_palette_window().visible) return;
        for (NSWindow *w in g_aside.allObjects) if (w == g_settings.window && !w.visible) [w orderBack:nil];
        [g_aside removeAllObjects];
    });
}

// Where its middle and its top are.
float bloodcast_form_middle(void) { return g_settings.window ? (float)NSMidX(g_settings.window.frame) : -1e6f; }
float bloodcast_form_top(void) { return g_settings.window ? (float)NSMaxY(g_settings.window.frame) : -1e6f; }
float bloodcast_form_room(uint64_t side) {
    const NSRect r = (g_settings.window.screen ?: NSScreen.mainScreen).visibleFrame;
    return (float)(side == 0 ? r.origin.x : side == 1 ? r.origin.y : side == 2 ? r.size.width : r.size.height);
}

// Opens the window with `text` in it, on the display the pointer is on, or brings it to the front.
void bloodcast_form_open(const uint8_t *text, size_t len) {
    @autoreleasepool {
        BOOL fresh = !g_settings;
        if (fresh) {
            [g_events removeAllObjects];
            g_settings = [BloodcastSettings new];
            [g_settings build];
        }
        [g_settings show:bloodcast_text_of(text, len)];
        NSWindow *w = g_settings.window;
        // It takes the place of the palette, also when that was only going to open there.
        NSWindow *p = bloodcast_palette_window();
        BOOL out = g_flowing && p.visible;
        if (fresh) {
            NSRect at = p.frame, room = (out ? p.screen : bloodcast_pointed_screen()).visibleFrame, f = w.frame;
            f.size.height = MIN(f.size.height, room.size.height);
            if (!p) at = NSMakeRect(NSMidX(room) - 380, NSMidY(room) - 250, 760, 500);
            f.origin.x = round(MAX(NSMinX(room), MIN(NSMidX(at) - f.size.width / 2, NSMaxX(room) - f.size.width)));
            f.origin.y = round(MAX(NSMinY(room), MIN(NSMaxY(at) - f.size.height, NSMaxY(room) - f.size.height)));
            [w setFrame:f display:NO];
        }
        if (!fresh && g_settings.flow.beat) { [g_settings flow:1]; out = NO; if (g_flowing) [p orderOut:nil]; }
        else if (fresh || out) {
            g_settings.came = out;
            g_settings.flow_to = w.frame;
            g_settings.flow_from = out ? bloodcast_palette_panel() : NSInsetRect(w.frame, 18, 14);
            g_settings.appears = !out;
            g_settings.flow.grown = 0;
            w.alphaValue = 0;
            if (!still()) [g_settings flow_to:0];
        }
        if (!out) [g_settings come_forward:20];
        if (out) {
            // The words of the palette go first. What is left of it looks like this window, which takes over then. They wait
            // until this one is made, has been drawn once and has the keyboard, all unseen: that takes a quarter of a second
            // the first time, and the glass would stand empty meanwhile.
            BloodcastSettings *s = g_settings;
            if (!still()) {
                [w orderWindow:NSWindowBelow relativeTo:p.windowNumber];
                [s flow_to:0.9];
                [CATransaction flush];
                [s flow_to:0];
            }
            bloodcast_ask_menu_bar();
            [s come_forward:20];
            [CATransaction flush];
            // What macOS has to tell a window that comes to the front would hold up the first steps.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, still() ? 0 : 20 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            if (g_flowing && g_settings == s) palette_words(0, still() ? 0.12 : 0.08);
            [CATransaction flush];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, still() ? 0 : 75 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                if (!g_flowing || g_settings != s) { s.window.alphaValue = 1; if (s) [s flow:1]; return; }
                if (still()) {
                    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.16; w.animator.alphaValue = 1; p.animator.alphaValue = 0; } completionHandler:^{ if (g_flowing) [p orderOut:nil]; }];
                    return;
                }
                w.alphaValue = 1;
                p.alphaValue = 0;
                [CATransaction flush];
                [p orderOut:nil];
                [s flow:1];
            });
            });
        } else if (w.alphaValue < 1 && still()) {
            [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.16; w.animator.alphaValue = 1; } completionHandler:nil];
        } else if (fresh) [g_settings flow:1];
    }
}

// A window keeps the side it was made to start from. For a language that starts from the other one, a new window takes its
// place, where it is.
static void turn_window(void) {
    BloodcastSettings *old = g_settings, *new = [BloodcastSettings new];
    NSWindow *was = old.window;
    BOOL key = was.keyWindow;
    [g_menu end];
    g_editor.then = nil;
    [g_editor end];
    [old.flow stop];
    was.delegate = nil;
    old.find.delegate = old.find_target.delegate = nil;
    g_settings = new;
    [new build];
    new.came = old.came;
    [new.window setFrame:was.frame display:NO];
    [new.window orderWindow:NSWindowAbove relativeTo:was.windowNumber];
    if (key) [new.window makeKeyAndOrderFront:nil];
    [was close];
}

// Shows `text`, if the window is open.
void bloodcast_form_show(const uint8_t *text, size_t len) {
    @autoreleasepool {
        if (g_settings && g_settings.from_right != bloodcast_from_right()) turn_window();
        [g_settings show:bloodcast_text_of(text, len)];
    }
}

// Closes the window. An alias that was still being typed is left behind as an event.
void bloodcast_form_close(void) {
    @autoreleasepool {
        BloodcastSettings *s = g_settings;
        [s.flow stop];
        [g_menu end];
        g_editor.then = nil;
        [g_editor end];
        s.window.delegate = nil;
        [s.window makeFirstResponder:nil];
        g_settings = nil;
        s.find.delegate = s.find_target.delegate = nil;
        if (s.handed && still()) {
            NSWindow *w = s.window;
            w.ignoresMouseEvents = YES;
            [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.16; w.animator.alphaValue = 0; } completionHandler:^{ [w close]; }];
        } else [s.window close];
    }
}

// Writes what the user did first and was not told of yet, as key, tab and value. Returns its length, or 0.
uint64_t bloodcast_form_event(uint8_t *out, size_t cap) {
    NSString *e = g_events.firstObject;
    if (!e) return 0;
    [g_events removeObjectAtIndex:0];
    return bloodcast_put_text(e, out, cap);
}

// Lets the user choose an app, and tells its name as the event `skipped`.
void bloodcast_form_choose_app(void) {
    if (!g_settings) return;
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.allowedContentTypes = @[UTTypeApplicationBundle];
    p.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
    p.prompt = W(@"Add");
    p.message = W(@"Choose an app whose copies Bloodcast should never keep.");
    [p beginSheetModalForWindow:g_settings.window completionHandler:^(NSModalResponse r) {
        NSString *path = r == NSModalResponseOK ? p.URL.path : nil;
        NSString *name = path ? [NSFileManager.defaultManager displayNameAtPath:path] : @"";
        // Finder can be set to show the ending.
        if (path) tell(@"skipped", [name.pathExtension isEqualToString:@"app"] ? name.stringByDeletingPathExtension : name);
    }];
}

void bloodcast_form_choose_export(void) {
    if (!g_settings) return;
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.allowedContentTypes = @[UTTypeJSON];
    p.prompt = W(@"Preview");
    p.message = W(@"Choose a .json export of snippets or quicklinks");
    [p beginSheetModalForWindow:g_settings.window completionHandler:^(NSModalResponse r) {
        if (r == NSModalResponseOK && p.URL.path) tell(@"import_file", p.URL.path);
    }];
}

// The settings window above is AppKit's own, so these do nothing here: the drawn one of Linux asks them.
void bloodcast_form_record(uint64_t on) {}
uint64_t bloodcast_desktop_colors(void) { return 0; }
void bloodcast_drag_window(void) {}
uint64_t bloodcast_fold_window(uint64_t now) { (void)now; return 0; }
uint64_t bloodcast_flow_came(void) { return 0; }

// For the self-check. Clicks the control that `form` named, as "switch:switch:files" or "push:clear", or a row
// of the sidebar as "side:2". Returns 0 when there is none.
uint64_t bloodcast_form_press(const uint8_t *name, size_t len) {
    NSString *n = bloodcast_text_of(name, len);
    if ([n hasPrefix:@"side:"]) { [g_settings.side selectRowIndexes:[NSIndexSet indexSetWithIndex:[g_settings.sides indexOfObjectIdenticalTo:g_settings.pages[(NSUInteger)[n substringFromIndex:5].integerValue]]] byExtendingSelection:NO]; return g_settings != nil; }
    NSView *v = g_settings.controls[n];
    if ([n hasPrefix:@"row:"]) {
        for (NSUInteger i = 0; i < g_settings.rows.count; i++) {
            if (![field(g_settings.rows[i], 1) isEqualToString:[n substringFromIndex:4]]) continue;
            v = ((BloodcastBind *)[g_settings.table viewAtColumn:0 row:(NSInteger)i makeIfNecessary:YES]).keys;
        }
    }
    if (![v isKindOfClass:NSControl.class]) return 0;
    [(NSControl *)v performClick:nil];
    return 1;
}

// For the self-check. Sends a real key to the window: `ch` with `mods` as in `bloodcast_shortcut_taken`.
void bloodcast_form_key(uint64_t ch, uint64_t code, uint64_t mods) {
    NSWindow *w = g_settings.window;
    unichar c = (unichar)ch;
    NSString *s = [NSString stringWithCharacters:&c length:1];
    NSEventModifierFlags f = (mods & 1 ? NSEventModifierFlagCommand : 0) | (mods & 2 ? NSEventModifierFlagShift : 0) | (mods & 4 ? NSEventModifierFlagOption : 0) | (mods & 8 ? NSEventModifierFlagControl : 0);
    NSEvent *e = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:f timestamp:NSProcessInfo.processInfo.systemUptime
                              windowNumber:w.windowNumber context:nil characters:s charactersIgnoringModifiers:s isARepeat:NO keyCode:(unsigned short)code];
    [NSApp postEvent:e atStart:NO];
}

// For the self-check: 1 the window is on screen, 2 it has the keyboard, 4 Bloodcast is the app in front, 8 no
// ordinary window of another app is above it, 16 all three of its buttons work.
uint64_t bloodcast_form_state(void) {
    NSWindow *w = g_settings.window;
    if (!w) return 0;
    uint64_t state = (w.visible ? 1 : 0) | (w.keyWindow ? 2 : 0) | (NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == getpid() ? 4 : 0);
    NSArray *all = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    for (NSDictionary *o in all) {
        if ([o[(__bridge NSString *)kCGWindowLayer] intValue] != 0) continue;
        if ([o[(__bridge NSString *)kCGWindowNumber] integerValue] == w.windowNumber) state |= 8;
        break;
    }
    if ([w standardWindowButton:NSWindowCloseButton].enabled && [w standardWindowButton:NSWindowMiniaturizeButton].enabled && [w standardWindowButton:NSWindowZoomButton].enabled) state |= 16;
    return state;
}
