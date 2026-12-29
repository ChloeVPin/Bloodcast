// The glass of the search: its shade, its controls and the edge where its rows fade.
//
// Layers, bottom to top: Blood's panel glass, a dark scrim, Blood's Metal view (search field and
// rows), one NSGlassEffectView per control, then Blood's overlay Metal view (control labels). The
// glass therefore bends the rows that scroll beneath it. It never takes clicks.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

#define MAX_CONTROLS 7
// The last of them are the round buttons beside a bar, which look as if they were cut from it.
#define ROUND(i) ((i) >= MAX_CONTROLS - 3)

#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
API_AVAILABLE(macos(26.0))
@interface BloodcastGlass : NSGlassEffectView
@end
@implementation BloodcastGlass
- (NSView *)hitTest:(NSPoint)point { (void)point; return nil; }
@end
#endif

static __weak NSView *g_root;
static NSView *g_scrim;
static CALayer *g_fade;
static CAGradientLayer *g_shade;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
static BloodcastGlass *g_controls[MAX_CONTROLS] API_AVAILABLE(macos(26.0));
#endif

// Whether it is light.
static BOOL g_light;

NSView *bloodcast_metal_in(NSView *root) {
    for (NSView *v in root.subviews) {
        if ([v.className isEqualToString:@"UiMetalView"]) return v;
    }
    return nil;
}

// The palette is the app's one panel; the settings window is an ordinary titled one.
NSWindow *bloodcast_palette_window(void) {
    if (g_root.window) return g_root.window;
    for (NSWindow *w in NSApp.windows) {
        if ([w isKindOfClass:NSPanel.class] && bloodcast_metal_in(w.contentView)) return w;
    }
    return nil;
}

// How far a point is inside a rounded box, negative outside. The upper corners have a radius of their own.
static float inside(float x, float y, float x0, float y0, float x1, float y1, float above, float below) {
    float r = y < (y0 + y1) / 2 ? above : below;
    float dx = fabsf(x - (x0 + x1) / 2) - (x1 - x0) / 2 + r, dy = fabsf(y - (y0 + y1) / 2) - (y1 - y0) / 2 + r;
    return r - hypotf(fmaxf(dx, 0), fmaxf(dy, 0)) - fminf(fmaxf(dx, dy), 0);
}

// Lets the rows fade along one rounded edge that follows the window's own, instead of being cut off. They are whole
// inside the margin and gone at the edge. `fade_h` is how far from the bottom they are whole. `edge` holds where the list
// starts, how far below that they are whole, how far from the bottom they are gone, how wide the list is, and the margin.
// Above the list and beside it everything is whole. Only the corners are drawn. macOS stretches what is between them.
#define CORNER 56
#define FADE_SCALE 2
#define PANEL_RADIUS 26.0f
static CALayer *g_rows, *g_rest;
static CGFloat g_head, g_wide;
static void sync_fade(NSView *metal, float fade_h, const float *edge) {
    static float drawn[5];
    static CGRect drawn_in;
    CGRect all = metal.layer.bounds;
    if (!(all.size.height > 0.0)) return;
    // Half points are finer than the eye sees, and spare drawing it for every step of a slow scroll.
    float head = edge[0], top = roundf(edge[1] * 2) / 2, gone = edge[2], wide = edge[3], margin = edge[4];
    float now[5] = { head, top, gone, bloodcast_from_right() ? -wide : wide, roundf(fade_h * 2) / 2 };
    if (g_fade && metal.layer.mask == g_fade && CGRectEqualToRect(drawn_in, all) && !memcmp(now, drawn, sizeof now)) return;
    memcpy(drawn, now, sizeof now);
    drawn_in = all;
    g_head = head;
    g_wide = wide;
    if (!g_fade) {
        g_fade = [CALayer layer];
        g_fade.masksToBounds = YES;
        g_rows = [CALayer layer];
        g_rest = [CALayer layer];
        g_rest.backgroundColor = NSColor.blackColor.CGColor;
        [g_fade addSublayer:g_rows];
        [g_fade addSublayer:g_rest];
    }
    int w = (2 * CORNER + 2) * FADE_SCALE, h = ((int)head + 2 * CORNER + 2) * FADE_SCALE;
    float pw = w / FADE_SCALE, ph = h / FADE_SCALE, bottom = now[4], more = fmaxf(0, bottom - gone - margin), at_top = top > 0 ? fminf(1, top / 28) : 0;
    NSMutableData *px = [NSMutableData dataWithLength:(size_t)w * h * 4];
    uint8_t *out = px.mutableBytes;
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
        float x = (i + 0.5f) / FADE_SCALE, y = (j + 0.5f) / FADE_SCALE, a = 1;
        if (y > head) {
            float in = inside(x, y, 0, head, pw, ph - gone, PANEL_RADIUS * at_top, PANEL_RADIUS);
            float out_by = -inside(x, y, margin, head + top, pw - margin, ph - bottom, (PANEL_RADIUS - margin + top) * at_top, PANEL_RADIUS - margin + more);
            a = in <= 0 ? 0 : out_by <= 0 ? 1 : in / (in + out_by);
            a = a * a * (3 - 2 * a);
        }
        out[((size_t)j * w + i) * 4 + 3] = (uint8_t)(a * 255 + 0.5f);
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGDataProviderRef from = CGDataProviderCreateWithCFData((__bridge CFDataRef)px);
    CGImageRef image = CGImageCreate(w, h, 8, 32, (size_t)w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast, from, NULL, false, kCGRenderingIntentDefault);
    g_rows.contents = (__bridge id)image;
    CGImageRelease(image);
    CGDataProviderRelease(from);
    CGColorSpaceRelease(space);
    g_rows.contentsScale = FADE_SCALE;
    g_rows.contentsCenter = CGRectMake(CORNER / pw, (head + CORNER) / ph, 2 / pw, 2 / ph);
    if (metal.layer.mask != g_fade) metal.layer.mask = g_fade;
}

NSView *bloodcast_words_view(void) { return bloodcast_metal_in(bloodcast_palette_window().contentView); }

CGFloat bloodcast_same_fade(CALayer *mask) {
    if (!g_fade) { mask.backgroundColor = NSColor.blackColor.CGColor; mask.frame = bloodcast_words_view().layer.bounds; return 0; }
    if (!mask.sublayers.count) for (int i = 0; i < 2; i++) [mask addSublayer:[CALayer layer]];
    mask.backgroundColor = nil;
    mask.frame = g_fade.frame;
    mask.masksToBounds = YES;
    CALayer *from[2] = { g_rows, g_rest };
    for (int i = 0; i < 2; i++) {
        CALayer *l = mask.sublayers[i];
        l.frame = from[i].frame;
        l.contents = from[i].contents;
        l.contentsScale = from[i].contentsScale;
        l.contentsCenter = from[i].contentsCenter;
        l.backgroundColor = from[i].backgroundColor;
    }
    return g_head;
}

#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
API_AVAILABLE(macos(26.0))
static void shade_round(BloodcastGlass *g) {
    NSView *v = g.contentView;
    if (!v) {
        g.style = NSGlassEffectViewStyleClear;
        g.contentView = v = [NSView new];
        v.wantsLayer = YES;
        v.layer.masksToBounds = YES;
        [v.layer addSublayer:[CAGradientLayer layer]];
    }
    v.layer.cornerRadius = g.bounds.size.height / 2;
    bloodcast_shade((CAGradientLayer *)v.layer.sublayers.firstObject, g.bounds, g_light);
}
#endif

void bloodcast_sync_shade(void) {
    static float drawn;
    const float now = bloodcast_solid() + (g_light ? 4 : 0);
    if (!g_scrim || !(g_scrim.bounds.size.height > 0.0)) return;
    if (!g_shade) g_shade = [CAGradientLayer layer];
    if (g_shade.superlayer != g_scrim.layer) [g_scrim.layer addSublayer:g_shade];
    else if (CGRectEqualToRect(g_shade.frame, g_scrim.layer.bounds) && drawn == now) return;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) if (drawn != now) for (int i = 0; i < MAX_CONTROLS; i++) if (ROUND(i) && g_controls[i]) shade_round(g_controls[i]);
#endif
    drawn = now;
    bloodcast_shade(g_shade, g_scrim.layer.bounds, g_light);
}

void bloodcast_glass_light(bool light) {
    g_light = light;
    bloodcast_sync_shade();
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) {
        for (int i = 0; i < MAX_CONTROLS; i++) g_controls[i].appearance = [NSAppearance appearanceNamed:g_light ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
    }
#endif
}

// Makes the window of the search this tall, with its upper edge where it was. What Blood draws keeps its size and hangs from
// the top, so nothing of it is laid out anew and what is further down is cut off. A click below a bar reaches what is there.
void bloodcast_palette_tall(float tall) {
    NSWindow *w = bloodcast_palette_window();
    const CGFloat scale = w.backingScaleFactor > 0 ? w.backingScaleFactor : 1, h = round(tall * scale) / scale;
    NSRect f = w.frame;
    if (!w || !(h > 0) || fabs(f.size.height - h) < 0.01) return;
    for (NSView *v in w.contentView.subviews) if ([v.layer isKindOfClass:CAMetalLayer.class]) v.autoresizingMask = NSViewMinYMargin;
    f.origin.y += f.size.height - h;
    f.size.height = h;
    [w setFrame:f display:NO];
}

// Gives the glass of the panel its width and corners. The rows end where it does, and fade along its lower edge.
static void sync_shape(NSView *root, NSView *metal, float wide, float tall, float radius) {
    const NSSize all = root.bounds.size;
    const bool whole = wide >= all.width && tall >= all.height;
    const NSRect frame = NSMakeRect(bloodcast_from_right() ? all.width - wide : 0, root.isFlipped ? 0 : all.height - tall, wide, tall);
    root.layer.cornerRadius = radius;
    for (NSView *v in root.subviews) {
        const bool panel = [v.className isEqualToString:@"NSGlassEffectView"];
        if (!panel && v != g_scrim) continue;
        if (!NSEqualRects(v.frame, frame)) v.frame = frame;
        // The window cuts them to its own corners.
        if (panel && [[v valueForKey:@"cornerRadius"] doubleValue] != radius) [v setValue:@(radius) forKey:@"cornerRadius"];
        if (!panel) v.layer.cornerRadius = whole ? 0 : radius, v.layer.cornerCurve = kCACornerCurveContinuous, v.layer.masksToBounds = !whole;
    }
    if (!g_fade) return;
    // What is drawn of the edge is taller than a bar, and cut to it.
    const CGFloat shown = fmax(tall, g_head + 2 * CORNER + 2), rows = fmin(g_wide, wide), rest = fmax(0, wide - rows);
    const bool right = bloodcast_from_right(), down = g_fade.contentsAreFlipped;
    g_fade.frame = CGRectMake(0, down ? 0 : metal.layer.bounds.size.height - tall, all.width, tall);
    const CGFloat y = down ? 0 : tall - shown;
    g_rows.frame = CGRectMake(right ? all.width - rows : 0, y, rows, shown);
    g_rest.frame = CGRectMake(right ? all.width - wide : rows, y, rest, shown);
}

// Lays the scrim, the edge where rows fade, and one glass control for each (x, y, w, h, corner radius, opacity) in
// `rects`, in points from the window's top left. `edge` goes on after what `sync_fade` takes with the width of the panel, its
// height and its corners. A control with no size is hidden. `scrim_alpha` is for Linux. Returns 1,
// or 0 when native glass is unavailable.
uint64_t bloodcast_glass_sync(float scrim_alpha, float fade_h, const float *edge, size_t edges, const float *rects, size_t count) {
    (void)scrim_alpha;
    if (![NSThread isMainThread]) return 0;
    // It has all its height for as long as the glass moves: macOS shows a new size and what is in it a moment apart.
    if (edges == 8) bloodcast_palette_tall(edge[6] > edge[0] + 0.01f ? bloodcast_words_view().bounds.size.height : edge[0]);
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) {
        NSView *root = g_root;
        NSView *metal = root ? bloodcast_metal_in(root) : nil;
        if (!metal) {
            root = bloodcast_palette_window().contentView;
            metal = root ? bloodcast_metal_in(root) : nil;
            if (!metal) return 0;
            g_root = root;
            [g_scrim removeFromSuperview];
            g_scrim = nil;
            for (int i = 0; i < MAX_CONTROLS; i++) { [g_controls[i] removeFromSuperview]; g_controls[i] = nil; }
        }
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (!g_scrim) {
            g_scrim = [[NSView alloc] initWithFrame:root.bounds];
            g_scrim.wantsLayer = YES;
            g_scrim.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
            [root addSubview:g_scrim positioned:NSWindowBelow relativeTo:metal];
        }
        if (edges == 8) {
            sync_fade(metal, fade_h, edge);
            sync_shape(root, metal, edge[5], edge[6], edge[7]);
        }
        bloodcast_sync_shade();
        bloodcast_liquid(root.window);
        size_t n = count / 6;
        NSView *under = metal;
        for (size_t i = 0; i < MAX_CONTROLS; i++) {
            const float *r = rects + i * 6;
            if (i >= n || !(r[2] > 0.0f) || !(r[3] > 0.0f) || !(r[5] > 0.0f)) { g_controls[i].hidden = YES; if (g_controls[i]) under = g_controls[i]; continue; }
            CGFloat y = root.isFlipped ? r[1] : root.bounds.size.height - r[1] - r[3];
            NSRect frame = NSMakeRect(bloodcast_from_right() ? root.bounds.size.width - r[0] - r[2] : r[0], y, r[2], r[3]);
            BloodcastGlass *g = g_controls[i];
            if (!g) {
                g = [[BloodcastGlass alloc] initWithFrame:frame];
                g.style = NSGlassEffectViewStyleRegular;
                g.appearance = [NSAppearance appearanceNamed:g_light ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
                [root addSubview:g positioned:NSWindowAbove relativeTo:under];
                g_controls[i] = g;
            }
            under = g;
            g.hidden = NO;
            g.alphaValue = r[5];
            g.cornerRadius = r[4];
            if (!NSEqualRects(g.frame, frame)) g.frame = frame;
            if (ROUND(i) && !g.contentView) shade_round(g);
        }
        [CATransaction commit];
        return 1;
    }
#endif
    return 0;
}
