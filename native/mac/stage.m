// The small picture of the search in Settings: what it opens as, and what happens then. It is drawn like the search itself,
// with the outline of `bloodcast_rim`, and plays when something is chosen, when it comes on screen and when the pointer
// comes to it. In between nothing runs.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

#pragma mark Side by side

@implementation BloodcastPick {
    NSArray<NSString *> *values;
}
+ (instancetype)with:(NSArray<NSString *> *)pairs target:(id)target action:(SEL)action {
    BloodcastPick *p = [self new];
    NSMutableArray *values = [NSMutableArray array];
    p.segmentCount = (NSInteger)pairs.count / 2;
    p.trackingMode = NSSegmentSwitchTrackingSelectOne;
    p.segmentDistribution = NSSegmentDistributionFillProportionally;
    p.target = target;
    p.action = action;
    for (NSUInteger i = 0; i + 1 < pairs.count; i += 2) {
        [values addObject:pairs[i]];
        [p setLabel:pairs[i + 1] forSegment:(NSInteger)i / 2];
        // A number needs no more room than a word of three letters.
        if (pairs[i + 1].length < 3) [p setWidth:32 forSegment:(NSInteger)i / 2];
    }
    p->values = values;
    return p;
}
- (NSString *)value { return self.selectedSegment < 0 ? @"" : values[(NSUInteger)self.selectedSegment]; }
- (void)setValue:(NSString *)value {
    const NSUInteger at = [values indexOfObject:value];
    if (at != NSNotFound && self.selectedSegment != (NSInteger)at) self.selectedSegment = (NSInteger)at;
}
@end

#pragma mark The sunset

// The one behind the search in the films of What's New.
static CGImageRef sunset(size_t w, size_t h) CF_RETURNS_RETAINED {
    static const struct { unsigned c; double x, y, rx, ry, a, turn; } glow[] = {
        {0x4a1238, .2, .15, .8, .6, 1, 0}, {0xa81c3c, .62, .62, .75, .42, .95, -.15}, {0xea4a45, .8, .62, .5, .26, .95, -.18},
        {0xff9562, .95, .55, .32, .17, .95, -.2}, {0xffd2a6, 1.05, .5, .2, .1, .85, -.2}, {0x5a2a78, -.05, .75, .3, .5, .75, 0} };
    NSMutableData *d = [NSMutableData dataWithLength:w * h * 4];
    uint8_t *px = d.mutableBytes;
    uint32_t seed = 1;
    for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) {
        double u = (double)x / w, v = (double)y / h, c[3] = {0x1b, 0x0a, 0x1c};
        for (size_t i = 0; i < sizeof glow / sizeof *glow; i++) {
            const double X = u - glow[i].x, Y = v - glow[i].y, co = cos(glow[i].turn), si = sin(glow[i].turn);
            const double p = (X * co + Y * si) / glow[i].rx, q = (-X * si + Y * co) / glow[i].ry, m = exp(-(p * p + q * q)) * glow[i].a;
            for (int k = 0; k < 3; k++) c[k] += (((glow[i].c >> (16 - 8 * k)) & 255) - c[k]) * m;
        }
        seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5;
        // Or a slow gradient shows steps.
        const double grain = (seed % 1000) / 1000.0 * 3 - 1.5;
        for (int k = 0; k < 3; k++) px[(y * w + x) * 4 + (size_t)k] = (uint8_t)fmax(0, fmin(255, c[k] + grain + 0.5));
        px[(y * w + x) * 4 + 3] = 255;
    }
    CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGDataProviderRef from = CGDataProviderCreateWithCFData((__bridge CFDataRef)d);
    CGImageRef image = CGImageCreate(w, h, 8, 32, w * 4, rgb, (CGBitmapInfo)kCGImageAlphaNoneSkipLast, from, NULL, true, kCGRenderingIntentDefault);
    CGDataProviderRelease(from);
    CGColorSpaceRelease(rgb);
    return image;
}

#pragma mark The picture

// As in the search, in its points: see palette.blood, drop.blood and bubbles.blood.
#define WIDE 760.0
#define HEAD 56.0
#define TALL 420.0
#define STEP 64.0
#define MELT 0.36
#define DROP_ROW 34.0
#define DROP_BEND 40.0
#define PANEL 26.0
#define INSET 24.0
#define WORDS 54.0
#define ROW 38.0
#define VIEWS 6
#define ROWS 7

// What moves, each on its own spring.
enum { BUBBLES, OPEN, DROP, CROSS, POINTER, HAND_X, HAND_Y, MOVING };
typedef struct { double is, speed, to, takes, bounce; } Spring;

static bool step(Spring *s, double dt) {
    if (fabs(s->is - s->to) < 0.0005 && fabs(s->speed) < 0.005) { s->is = s->to; s->speed = 0; return false; }
    const double w = 2 * M_PI / s->takes, z = 1 - s->bounce;
    for (int i = 0; i < 4; i++) {
        s->speed += (-w * w * (s->is - s->to) - 2 * z * w * s->speed) * dt / 4;
        s->is += s->speed * dt / 4;
    }
    return true;
}
static double part(double x) { return fmin(1, fmax(0, x)); }

@implementation BloodcastSample {
    NSString *style;
    NSUInteger bubbles, typed;
    NSArray<NSString *> *said;
    Spring move[MOVING];
    CADisplayLink *beat;
    CFTimeInterval last, gone;
    // What is still to be played, each with its time, and when that began. 0 when nothing is.
    NSArray<NSArray *> *play;
    CFTimeInterval began;
    NSUInteger next;
    CALayer *back, *inner, *light, *sign, *cross, *caret, *pointer, *views[VIEWS], *signs[VIEWS], *rows[ROWS];
    CATextLayer *hint, *word, *names[VIEWS];
    CAShapeLayer *plate, *cut;
    bool dark;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    self.wantsLayer = YES;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.accessibilityElement = NO;
    self.layer.masksToBounds = YES;
    back = [CALayer layer];
    CGImageRef sky = sunset(320, 110);
    back.contents = (__bridge id)sky;
    CGImageRelease(sky);
    plate = [CAShapeLayer layer];
    plate.shadowOpacity = 0.45f;
    plate.shadowRadius = 9;
    plate.shadowOffset = CGSizeMake(0, -4);
    plate.lineWidth = 0.5;
    inner = [CALayer layer];
    cut = [CAShapeLayer layer];
    inner.mask = cut;
    light = [CALayer layer];
    for (CALayer *l in @[back, plate, inner]) [self.layer addSublayer:l];
    [inner addSublayer:light];
    for (int i = 0; i < ROWS; i++) {
        rows[i] = [CALayer layer];
        for (int k = 0; k < 3; k++) [rows[i] addSublayer:[CALayer layer]];
        [inner addSublayer:rows[i]];
    }
    for (int i = 0; i < VIEWS; i++) {
        [inner addSublayer:views[i] = [CALayer layer]];
        [inner addSublayer:signs[i] = [CALayer layer]];
        [inner addSublayer:names[i] = [CATextLayer layer]];
    }
    [inner addSublayer:sign = [CALayer layer]];
    [inner addSublayer:cross = [CALayer layer]];
    [inner addSublayer:hint = [CATextLayer layer]];
    [inner addSublayer:word = [CATextLayer layer]];
    [inner addSublayer:caret = [CALayer layer]];
    pointer = [CALayer layer];
    [self.layer addSublayer:pointer];
    const Spring start[MOVING] = {
        [BUBBLES] = { 0, 0, 0, 0.45, 0 }, [OPEN] = { 0, 0, 0, 0.62, 0 }, [DROP] = { 0, 0, 0, 0.46, 0.16 }, [CROSS] = { 0, 0, 0, 0.2, 0 },
        [POINTER] = { 0, 0, 0, 0.25, 0 }, [HAND_X] = { 320, 0, 320, 0.6, 0 }, [HAND_Y] = { 190, 0, 190, 0.6, 0 },
    };
    memcpy(move, start, sizeof move);
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect owner:self userInfo:nil]];
    return self;
}
- (NSSize)intrinsicContentSize { return NSMakeSize(NSViewNoIntrinsicMetric, 186); }
- (BOOL)mouseDownCanMoveWindow { return NO; }

#pragma mark What it shows

- (void)show:(NSArray<NSString *> *)line {
    NSString *was = style;
    const NSUInteger had = bubbles;
    style = line[1];
    bubbles = (NSUInteger)line[2].integerValue;
    said = line;
    if (![style isEqualToString:was]) {
        // From one to the other it moves, and only the first one is there at once.
        [self rest:was == nil];
        [self dress];
        [self play_after:was ? 0.7 : 0.9];
    } else if (bubbles != had) {
        [self rest:NO];
        play = nil;
        [self dress];
    }
}

// As it is when nobody touches it.
- (void)rest:(BOOL)now {
    typed = 0;
    move[BUBBLES].to = [style isEqualToString:@"bubbles"] ? bubbles : 0;
    move[OPEN].to = [style isEqualToString:@"off"];
    move[DROP].to = move[CROSS].to = [style isEqualToString:@"list"] && bloodcast_less_motion() ? 1 : 0;
    move[POINTER].to = 0;
    if (now || bloodcast_less_motion()) for (int i = 0; i < MOVING; i++) { move[i].is = move[i].to; move[i].speed = 0; }
    [self run];
}

// Plays what the style does, once.
- (void)play_after:(double)wait {
    if (bloodcast_less_motion() || !self.window) return;
    NSMutableArray *all = [NSMutableArray array];
    __block double at = wait;
    void (^then)(double, NSString *) = ^(double later, NSString *what) { at += later; [all addObject:@[@(at), what]]; };
    if ([style isEqualToString:@"list"]) {
        then(0, @"come"); then(0.75, @"press"); then(2.1, @"press"); then(0.25, @"go"); then(0.55, @"n");
    } else then(0, @"n");
    then(0.16, @"no");
    then(2.2, @"n"); then(0.12, @"");
    play = all;
    next = 0;
    began = CACurrentMediaTime();
    [self run];
}

- (void)act:(NSString *)what {
    if ([what isEqualToString:@"come"]) {
        move[HAND_X].is = 300; move[HAND_Y].is = 170; move[HAND_X].speed = move[HAND_Y].speed = 0;
        move[HAND_X].to = 36; move[HAND_Y].to = 32; move[POINTER].to = 1;
    } else if ([what isEqualToString:@"press"]) {
        move[DROP].to = move[CROSS].to = !move[DROP].to;
    } else if ([what isEqualToString:@"go"]) move[POINTER].to = 0;
    else {
        typed = what.length;
        if (![style isEqualToString:@"off"]) move[OPEN].to = typed > 0;
    }
}

- (void)mouseEntered:(NSEvent *)e { (void)e; if (!play) [self play_after:0.15]; }
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!self.window) { [beat invalidate]; beat = nil; gone = CACurrentMediaTime(); return; }
    [self run];
    // Not when the page was only made anew around it.
    if (style && !play && CACurrentMediaTime() - gone > 0.5) [self play_after:0.9];
}
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; [self dress]; }
- (void)viewDidChangeBackingProperties { [super viewDidChangeBackingProperties]; [self dress]; }
- (void)layout { [super layout]; [self dress]; }

#pragma mark Moving

- (void)run {
    if (!self.window) return;
    if (!beat) {
        beat = [self displayLinkWithTarget:self selector:@selector(turn:)];
        [beat addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    if (beat.paused || !last) last = CACurrentMediaTime();
    beat.paused = NO;
}

- (void)turn:(CADisplayLink *)link {
    const CFTimeInterval now = CACurrentMediaTime();
    const double dt = fmin(0.05, now - last);
    last = now;
    while (play && next < play.count && now - began >= [play[next][0] doubleValue]) [self act:play[next++][1]];
    if (play && next >= play.count) play = nil;
    bool moves = false;
    for (int i = 0; i < MOVING; i++) moves |= step(&move[i], dt);
    [self draw_all];
    if (!moves && !play) link.paused = YES;
}

#pragma mark Drawing

static CATextLayer *say(CATextLayer *t, NSString *text, CGFloat pt, int role, NSColor *ink, CGFloat scale) {
    t.string = [[NSAttributedString alloc] initWithString:text attributes:@{ NSFontAttributeName: bloodcast_font(pt, role), NSForegroundColorAttributeName: ink }];
    t.contentsScale = scale;
    t.truncationMode = kCATruncationEnd;
    t.alignmentMode = bloodcast_from_right() ? kCAAlignmentRight : kCAAlignmentLeft;
    return t;
}
static void put_sign(CALayer *l, NSString *name, NSColor *ink, CGFloat side, CGFloat scale) {
    NSImage *of = bloodcast_icon_named(name);
    NSImage *drawn = [NSImage imageWithSize:NSMakeSize(side, side) flipped:NO drawingHandler:^BOOL(NSRect r) {
        [of drawInRect:r];
        [ink set];
        NSRectFillUsingOperation(r, NSCompositingOperationSourceIn);
        return YES;
    }];
    l.contentsScale = scale;
    l.contents = [drawn layerContentsForContentsScale:scale];
}

- (CGFloat)scale { return fmin(0.6, (self.bounds.size.width - 40) / WIDE); }

// Everything that stays the same while it moves: the colors, the words and the signs.
- (void)dress {
    if (!style || !(self.bounds.size.width > 0)) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    dark = is_dark(self.effectiveAppearance);
    const CGFloat k = [self scale], px = self.window.backingScaleFactor > 0 ? self.window.backingScaleFactor : 2;
    NSColor *(^ink)(CGFloat) = ^(CGFloat a) { return [NSColor colorWithWhite:self->dark ? 1 : 0 alpha:a]; };
    back.frame = self.bounds;
    back.contentsGravity = kCAGravityResizeAspectFill;
    plate.fillColor = (dark ? [NSColor colorWithSRGBRed:0.045 green:0.035 blue:0.04 alpha:0.86] : [NSColor colorWithSRGBRed:0.972 green:0.968 blue:0.972 alpha:0.86]).CGColor;
    plate.strokeColor = [NSColor colorWithWhite:1 alpha:dark ? 0.22 : 0.8].CGColor;
    cut.fillColor = NSColor.blackColor.CGColor;
    light.backgroundColor = ink(0.09).CGColor;
    light.cornerRadius = 9 * k;
    say(hint, said[3], 20 * k, TYPE_TEXT, ink(dark ? 0.36 : 0.4), px);
    say(word, @"no", 20 * k, TYPE_TEXT, ink(0.92), px).truncationMode = kCATruncationNone;
    word.masksToBounds = YES;
    caret.backgroundColor = NSColor.controlAccentColor.CGColor;
    put_sign(sign, @"search", ink(0.7), 20 * k, px);
    put_sign(cross, @"cross", ink(0.7), 20 * k, px);
    for (NSUInteger i = 0; i < VIEWS; i++) {
        NSString *name = 5 + 2 * i < said.count ? said[5 + 2 * i] : @"", *title = 6 + 2 * i < said.count ? said[6 + 2 * i] : @"";
        put_sign(views[i], name, ink(0.7), 20 * k, px);
        put_sign(signs[i], name, ink(0.8), 16 * k, px);
        say(names[i], title, 13 * k, TYPE_TITLE, ink(0.86), px);
    }
    for (int i = 0; i < ROWS; i++) for (int j = 0; j < 3; j++) {
        CALayer *l = rows[i].sublayers[(NSUInteger)j];
        l.backgroundColor = ink(j ? (j == 1 ? 0.34 : 0.16) : 0.2).CGColor;
        l.cornerRadius = (j ? 3.5 : 6) * k;
    }
    NSCursor *arrow = NSCursor.arrowCursor;
    pointer.contents = [arrow.image layerContentsForContentsScale:px];
    pointer.bounds = CGRectMake(0, 0, arrow.image.size.width, arrow.image.size.height);
    pointer.anchorPoint = CGPointMake(arrow.hotSpot.x / arrow.image.size.width, 1 - arrow.hotSpot.y / arrow.image.size.height);
    [CATransaction commit];
    [self draw_all];
}

- (void)draw_all {
    if (!style || !(self.bounds.size.width > 0)) return;
    const CGFloat k = [self scale], all_w = WIDE * k, x0 = round((self.bounds.size.width - all_w) / 2), top = self.bounds.size.height - 24;
    const bool right = bloodcast_from_right(), few = move[BUBBLES].is > 0.001;
    // First they melt, then it unfolds.
    const double open = move[OPEN].is, melted = few ? part(open / MELT) : 1, unfolded = few ? fmax(0, (open - MELT) / (1 - MELT)) : open, n = move[BUBBLES].is;
    const CGFloat tall = (HEAD + (TALL - HEAD) * unfolded) * k, d = HEAD * k, radius = d / 2 + (PANEL * k - d / 2) * part(unfolded);
    CGFloat widest = 0;
    for (int i = 0; i < VIEWS; i++) widest = fmax(widest, ceil(names[i].preferredFrameSize.width));
    const double drop = move[DROP].is, side = part(drop);
    const CGFloat full = WORDS * k + widest + INSET * k, low = d + (VIEWS * DROP_ROW + 8) * k * fmax(0, drop), across = d + (full - d) * side * (2 - side);
    const float hung[4] = { drop > 0.004 ? (float)across : 0, (float)low, (float)fmax(PANEL * k, d - low / 2), (float)fmin(DROP_BEND * k, fmax(0, low - tall - PANEL * k)) };
    // How far the last bubble has come out of what is before it.
    const double out = n - ceil(n) + 1;
    // How wide the bar is and how far they melt, and then where each begins and how wide it is.
    float wide[2 + 2 * VIEWS] = { (float)(melted < 1 ? (WIDE - n * STEP) * k : all_w), (float)(k * fmax(26 * part(melted * 3), 64 * out * (1 - out))) };
    int count = 0;
    if (melted < 1) for (; count < VIEWS && count < n; count++) {
        wide[2 + 2 * count] = (float)((fmin(WIDE - HEAD, WIDE - n * STEP + count * STEP + 8) - STEP * melted) * k);
        wide[3 + 2 * count] = (float)((HEAD + STEP * melted) * k);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    inner.frame = CGRectMake(x0, 0, all_w, self.bounds.size.height);
    plate.frame = cut.frame = inner.frame;
    cut.frame = inner.bounds;
    CGPathRef rim = bloodcast_rim(CGRectMake(right ? all_w - wide[0] : 0, top - tall, wide[0], tall), radius, hung, wide, count, all_w);
    // One line around all of it, and none where its parts overlap.
    CGPathRef whole = CGPathCreateCopyByNormalizing(rim, false);
    plate.path = plate.shadowPath = cut.path = whole;
    CGPathRelease(whole);
    CGPathRelease(rim);
    // From the left as it is read, or from the right.
    CGRect (^at)(CGFloat, CGFloat, CGFloat, CGFloat) = ^(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { return CGRectMake(right ? all_w - x - w : x, top - y - h, w, h); };
    const CGFloat s = 20 * k, lead = (INSET + 1) * k, words = WORDS * k, high = ceil(word.preferredFrameSize.height), mid = (d - high) / 2;
    sign.frame = cross.frame = at(lead - 2.5 * k, (d - s) / 2, s, s);
    cross.opacity = (float)part(2 * move[CROSS].is - 1);
    sign.opacity = (float)part(1 - 2 * move[CROSS].is);
    const CGFloat room = wide[0] - words - INSET * k;
    // A bar too short for all of it says less.
    NSString *full_hint = said[3], *less = said[4];
    NSString *now = [full_hint sizeWithAttributes:@{ NSFontAttributeName: bloodcast_font(20 * k, TYPE_TEXT) }].width > (WIDE - move[BUBBLES].to * STEP) * k - words - INSET * k ? less : full_hint;
    if (![[hint.string string] isEqualToString:now]) hint.string = [[NSAttributedString alloc] initWithString:now attributes:[hint.string attributesAtIndex:0 effectiveRange:NULL]];
    hint.hidden = typed > 0;
    hint.frame = at(words, mid, fmax(0, room), high);
    word.hidden = typed == 0;
    const CGFloat letters = typed ? ceil([[word.string attributedSubstringFromRange:NSMakeRange(0, typed)] size].width) : 0;
    word.frame = at(words, mid, letters, high);
    caret.frame = at(words + letters, (d - 22 * k) / 2, 1, 22 * k);
    const double shown = part(1 - drop * 3) * part(unfolded * 2);
    for (int i = 0; i < ROWS; i++) {
        const CGFloat y = d + (4 + i * ROW) * k;
        rows[i].frame = at(0, y, all_w, 34 * k);
        // After two letters fewer of them are left.
        rows[i].opacity = (float)(shown * (typed == 2 && i > 3 ? 0 : 1));
        const CGFloat w = (110 + (i * 53) % 90) * k, note = (44 + (i * 31) % 40) * k, line = 7 * k, h = 34 * k;
        CGRect (^in)(CGFloat, CGFloat, CGFloat) = ^(CGFloat x, CGFloat iw, CGFloat ih) { return CGRectMake(right ? all_w - x - iw : x, (h - ih) / 2, iw, ih); };
        rows[i].sublayers[0].frame = in(INSET * k, 22 * k, 22 * k);
        rows[i].sublayers[1].frame = in(words, w, line);
        rows[i].sublayers[2].frame = in(all_w - INSET * k - note, note, line);
    }
    light.frame = at(17 * k, d + 4 * k, all_w - 34 * k, 34 * k);
    light.opacity = (float)shown;
    for (int i = 0; i < VIEWS; i++) {
        const CGFloat y = d + i * DROP_ROW * k, h = ceil(names[i].preferredFrameSize.height), g = 16 * k;
        const double seen = part((low - y - DROP_ROW * k + 14 * k) / (14 * k)) * (move[DROP].to > 0 ? 1 : drop * drop * drop);
        signs[i].frame = at(INSET * k, y + (DROP_ROW * k - g) / 2, g, g);
        names[i].frame = at(words, y + (DROP_ROW * k - h) / 2, widest + 2, h);
        signs[i].opacity = (float)seen;
        names[i].opacity = (float)(seen * part((across - words - names[i].preferredFrameSize.width) / (14 * k)));
        // The sign in a bubble keeps its distance from the end of it.
        views[i].hidden = i >= count;
        if (i < count) {
            const CGFloat bx = wide[2 + 2 * i] + wide[3 + 2 * i] - d / 2 - s / 2;
            views[i].frame = at(bx, (d - s) / 2, s, s);
            views[i].opacity = (float)(part(1 - melted * 3) * (i == count - 1 ? part(2 * out - 1) : 1));
        }
    }
    pointer.position = CGPointMake(right ? x0 + all_w - move[HAND_X].is * k : x0 + move[HAND_X].is * k, top - move[HAND_Y].is * k);
    pointer.opacity = (float)part(move[POINTER].is);
    [CATransaction commit];
}
@end
