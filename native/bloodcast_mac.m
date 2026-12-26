// The parts of Bloodcast that need macOS directly: Liquid Glass controls, running apps, clipboard
// privacy marks, pasting and the screen lock.
//
// Layers, bottom to top: Blood's panel glass, a dark scrim, Blood's Metal view (search field and
// rows), one NSGlassEffectView per control, then Blood's overlay Metal view (control labels). The
// glass therefore bends the rows that scroll beneath it. It never takes clicks.
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <QuartzCore/QuartzCore.h>
#include <stddef.h>
#include <stdint.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <spawn.h>
#include <crt_externs.h>
#include <signal.h>
#include <string.h>
#include <sys/wait.h>

#define MAX_CONTROLS 4

API_AVAILABLE(macos(26.0))
@interface BloodcastGlass : NSGlassEffectView
@end
@implementation BloodcastGlass
- (NSView *)hitTest:(NSPoint)point { (void)point; return nil; }
@end

static __weak NSView *g_root;
static NSView *g_scrim;
static CAGradientLayer *g_fade;
static BloodcastGlass *g_controls[MAX_CONTROLS] API_AVAILABLE(macos(26.0));

static NSView *metal_view_in(NSView *root) {
    for (NSView *v in root.subviews) {
        if ([v.className isEqualToString:@"UiMetalView"]) return v;
    }
    return nil;
}

// Fades the bottom `fade_h` points of the row layer, so rows dissolve beneath the footer.
static void sync_fade(NSView *metal, float fade_h) {
    CGFloat h = metal.bounds.size.height;
    if (!(h > 0.0)) return;
    if (!g_fade) {
        g_fade = [CAGradientLayer layer];
        g_fade.colors = @[(id)NSColor.blackColor.CGColor, (id)NSColor.blackColor.CGColor,
                          (id)[NSColor colorWithWhite:0.0 alpha:0.12].CGColor];
    }
    bool top_down = metal.layer.contentsAreFlipped || metal.isFlipped;
    g_fade.startPoint = CGPointMake(0.5, top_down ? 0.0 : 1.0);
    g_fade.endPoint = CGPointMake(0.5, top_down ? 1.0 : 0.0);
    g_fade.locations = @[@0.0, @(1.0 - fade_h / h), @1.0];
    if (!CGRectEqualToRect(g_fade.frame, metal.layer.bounds)) g_fade.frame = metal.layer.bounds;
    if (metal.layer.mask != g_fade) metal.layer.mask = g_fade;
}

// Lays the scrim (black at `scrim_alpha`), the bottom fade, and one glass control for each
// (x, y, w, h, corner radius) in `rects`, in points from the window's top left. A control with no
// size is hidden. Returns 1, or 0 when native glass is unavailable.
uint64_t bloodcast_glass_sync(float scrim_alpha, float fade_h, const float *rects, size_t count) {
    if (![NSThread isMainThread]) return 0;
    if (@available(macOS 26.0, *)) {
        NSView *root = g_root;
        NSView *metal = root ? metal_view_in(root) : nil;
        if (!metal) {
            for (NSWindow *w in NSApp.windows) {
                metal = metal_view_in(w.contentView);
                if (metal) { root = w.contentView; break; }
            }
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
        g_scrim.layer.backgroundColor = [NSColor colorWithSRGBRed:0.066 green:0.034 blue:0.044 alpha:scrim_alpha].CGColor;
        sync_fade(metal, fade_h);
        size_t n = count / 5;
        for (size_t i = 0; i < MAX_CONTROLS; i++) {
            const float *r = rects + i * 5;
            if (i >= n || !(r[2] > 0.0f) || !(r[3] > 0.0f)) { g_controls[i].hidden = YES; continue; }
            CGFloat y = root.isFlipped ? r[1] : root.bounds.size.height - r[1] - r[3];
            NSRect frame = NSMakeRect(r[0], y, r[2], r[3]);
            BloodcastGlass *g = g_controls[i];
            if (!g) {
                g = [[BloodcastGlass alloc] initWithFrame:frame];
                g.style = NSGlassEffectViewStyleRegular;
                g.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
                [root addSubview:g positioned:NSWindowAbove relativeTo:metal];
                g_controls[i] = g;
            }
            g.hidden = NO;
            g.cornerRadius = r[4];
            if (!NSEqualRects(g.frame, frame)) g.frame = frame;
        }
        [CATransaction commit];
        return 1;
    }
    return 0;
}

// Writes the bundle file names of running apps, one per line. Returns the byte count.
uint64_t bloodcast_running_apps(uint8_t *out, size_t cap) {
    NSMutableString *all = [NSMutableString string];
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        NSString *name = app.bundleURL.lastPathComponent;
        if (name && app.activationPolicy == NSApplicationActivationPolicyRegular) [all appendFormat:@"%@\n", name];
    }
    NSData *d = [all dataUsingEncoding:NSUTF8StringEncoding];
    if (d.length > cap) return 0;
    memcpy(out, d.bytes, d.length);
    return d.length;
}

// Asks a running app to quit, matched by bundle file name; it can still show its save sheet.
// Returns how many instances were asked.
uint64_t bloodcast_quit_app(const uint8_t *path, size_t len) {
    NSString *p = [[NSString alloc] initWithBytes:path length:len encoding:NSUTF8StringEncoding];
    uint64_t n = 0;
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        if (app.activationPolicy != NSApplicationActivationPolicyRegular) continue;
        if ([app.bundleURL.lastPathComponent isEqualToString:p.lastPathComponent] && [app terminate]) n++;
    }
    return n;
}

// Runs a user's own command through `zsh -lc`, in its own session and without input or output. macOS
// normally lets a child use its parent's permissions, such as Accessibility; this child gives them up
// and has to ask for its own. The call for that is private, so it is looked up at run time, and
// without it nothing runs. Returns 1 when the command started.
uint64_t bloodcast_run_command(const uint8_t *command, size_t len) {
    int (*disclaim)(posix_spawnattr_t *, int) =
        (int (*)(posix_spawnattr_t *, int))dlsym(RTLD_DEFAULT, "responsibility_spawnattrs_setdisclaim");
    NSString *text = [[NSString alloc] initWithBytes:command length:len encoding:NSUTF8StringEncoding];
    if (!disclaim || !text || memchr(command, 0, len)) return 0;
    posix_spawnattr_t attr;
    posix_spawn_file_actions_t files;
    if (posix_spawnattr_init(&attr) != 0) return 0;
    if (posix_spawn_file_actions_init(&files) != 0) { posix_spawnattr_destroy(&attr); return 0; }
    sigset_t none, all;
    sigemptyset(&none);
    sigfillset(&all);
    char *argv[] = {"zsh", "-lc", (char *)text.UTF8String, NULL};
    pid_t pid = 0;
    bool ok = disclaim(&attr, 1) == 0
        && posix_spawnattr_setsigmask(&attr, &none) == 0
        && posix_spawnattr_setsigdefault(&attr, &all) == 0
        && posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF) == 0
        && posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0) == 0
        && posix_spawn_file_actions_addopen(&files, 1, "/dev/null", O_WRONLY, 0) == 0
        && posix_spawn_file_actions_addopen(&files, 2, "/dev/null", O_WRONLY, 0) == 0
        && posix_spawn(&pid, "/bin/zsh", &files, &attr, argv, *_NSGetEnviron()) == 0;
    posix_spawn_file_actions_destroy(&files);
    posix_spawnattr_destroy(&attr);
    if (!ok) return 0;
    // Collect it when it ends, or it would stay behind as a zombie.
    dispatch_source_t ended = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)pid, DISPATCH_PROC_EXIT, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    dispatch_source_set_event_handler(ended, ^{
        waitpid(pid, NULL, 0);
        dispatch_source_cancel(ended);
    });
    dispatch_resume(ended);
    return 1;
}

// The clipboard's change count, negative when its owner marked the content as secret or temporary
// (the nspasteboard.org types password managers set).
int64_t bloodcast_clipboard_stamp(void) {
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    int64_t count = (int64_t)pb.changeCount + 1;
    NSArray *marks = @[@"org.nspasteboard.ConcealedType", @"org.nspasteboard.TransientType",
                       @"org.nspasteboard.AutoGeneratedType", @"com.agilebits.onepassword"];
    return [pb availableTypeFromArray:marks] ? -count : count;
}

// Locks the screen at once. macOS has no public call for this, so it is looked up at run time.
// Returns 0 when it is missing.
uint64_t bloodcast_lock_screen(void) {
    void *lib = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY);
    int (*lock)(void) = lib ? (int (*)(void))dlsym(lib, "SACLockScreenImmediate") : NULL;
    if (!lock) return 0;
    lock();
    return 1;
}

// The app that was in front when the palette opened; pasting goes there and nowhere else.
static pid_t g_target;

// Writes the frontmost app's name, or nothing when that is this app. With `remember`, it becomes the
// paste target. Returns the byte count.
uint64_t bloodcast_front_app(uint64_t remember, uint8_t *out, size_t cap) {
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (app.processIdentifier == getpid()) app = nil;
    if (remember) g_target = app ? app.processIdentifier : 0;
    NSData *d = [app.localizedName dataUsingEncoding:NSUTF8StringEncoding];
    if (!d || d.length > cap) return 0;
    memcpy(out, d.bytes, d.length);
    return d.length;
}

// Whether macOS lets this app press keys in others (the Accessibility permission). With `ask`, macOS
// shows its own request.
uint64_t bloodcast_can_paste(uint64_t ask) {
    NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @(ask != 0)};
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options) ? 1 : 0;
}

// The key that types "v" in the current layout, so Cmd+V is right on Dvorak and others too.
static CGKeyCode v_key(void) {
    TISInputSourceRef source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
    CFDataRef data = source ? TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) : NULL;
    CGKeyCode found = kVK_ANSI_V;
    if (data) {
        const UCKeyboardLayout *layout = (const UCKeyboardLayout *)CFDataGetBytePtr(data);
        for (CGKeyCode k = 0; k < 50; k++) {
            UInt32 dead = 0;
            UniChar ch[4];
            UniCharCount n = 0;
            OSStatus ok = UCKeyTranslate(layout, k, kUCKeyActionDown, (cmdKey >> 8) & 0xFF, LMGetKbdType(),
                                         kUCKeyTranslateNoDeadKeysMask, &dead, 4, &n, ch);
            if (ok == noErr && n == 1 && ch[0] == 'v') { found = k; break; }
        }
    }
    if (source) CFRelease(source);
    return found;
}

static void press_cmd_v(void) {
    CGKeyCode key = v_key();
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStateCombinedSessionState);
    for (int down = 1; down >= 0; down--) {
        CGEventRef e = CGEventCreateKeyboardEvent(source, key, down == 1);
        if (!e) continue;
        CGEventSetFlags(e, kCGEventFlagMaskCommand);
        CGEventPost(kCGHIDEventTap, e);
        CFRelease(e);
    }
    if (source) CFRelease(source);
}

static bool target_in_front(void) {
    return g_target > 0 && NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == g_target;
}

// Waits up to half a second for the target to come forward. If another app does instead, nothing is
// pressed, and the text stays on the clipboard.
static void paste_when_ready(int tries) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (!target_in_front()) {
            if (tries > 0) paste_when_ready(tries - 1);
            return;
        }
        // Its window needs a moment more to take the keyboard.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            if (target_in_front()) press_cmd_v();
        });
    });
}

// Presses Cmd+V in the app remembered by `bloodcast_front_app`, once the palette has made way for it.
uint64_t bloodcast_paste(void) {
    if (g_target <= 0 || !bloodcast_can_paste(0)) return 0;
    paste_when_ready(25);
    return 1;
}

// Icons are drawn here at their exact pixel size, because Blood's own icon path scales app icons from
// 64 pixels in one step and blends edges in linear light, which looks blotchy at 1x.

static double to_linear(double c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); }

static NSColor *rgb_color(uint32_t v) {
    return [NSColor colorWithSRGBRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1.0];
}

static CGContextRef bitmap(uint8_t *px, size_t side) {
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(px, side, side, 8, side * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    return c;
}

static void draw_image(CGContextRef c, NSImage *image, NSRect at) {
    NSGraphicsContext *before = NSGraphicsContext.currentContext;
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
    NSGraphicsContext.currentContext.imageInterpolation = NSImageInterpolationHigh;
    [image drawInRect:at fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
    NSGraphicsContext.currentContext = before;
}

// The interface icons, as SVG by name.
static const struct { const char *name, *svg; } k_icons[] = {
    // The bolt of assets/Bloodcast.icon.
    {"bloodcast", "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"16\" height=\"16\" viewBox=\"0 0 16 16\" stroke=\"#000\" stroke-width=\"0.833\" stroke-linejoin=\"round\"><path d=\"M8.772 2.336 L3.183 8.753 C3.014 8.947 3.152 9.25 3.409 9.25 L7.137 9.25 C7.326 9.25 7.467 9.421 7.432 9.606 L6.708 13.41 C6.65 13.711 7.027 13.895 7.228 13.664 L12.817 7.247 C12.986 7.053 12.848 6.75 12.591 6.75 L8.863 6.75 C8.674 6.75 8.533 6.579 8.568 6.394 L9.292 2.59 C9.35 2.289 8.973 2.105 8.772 2.336 Z\"/></svg>"},
#include "icons.inc"
};

static NSImage *icon_named(NSString *name) {
    for (size_t i = 0; i < sizeof k_icons / sizeof *k_icons; i++) {
        if (![name isEqualToString:@(k_icons[i].name)]) continue;
        return [[NSImage alloc] initWithData:[NSData dataWithBytes:k_icons[i].svg length:strlen(k_icons[i].svg)]];
    }
    return nil;
}

// The coverage of icon `name` at `pt` points in a side x side box, one byte per pixel. Of sixteen
// sub-pixel positions around the centre it keeps the one with the crispest edges.
static NSData *icon_coverage(NSString *name, double pt, double scale, size_t side) {
    NSImage *image = icon_named(name);
    if (!image) return nil;
    NSSize size = NSMakeSize(round(pt * scale), round(pt * scale));
    image.size = size;
    NSMutableData *best = nil;
    double best_score = -1.0;
    for (int step = 0; step < 16; step++) {
        NSMutableData *px = [NSMutableData dataWithLength:side * side * 4];
        CGContextRef c = bitmap(px.mutableBytes, side);
        if (!c) return nil;
        double x = floor((side - size.width) / 2.0) + (step % 4) * 0.25, y = floor((side - size.height) / 2.0) + (step / 4) * 0.25;
        draw_image(c, image, NSMakeRect(x, y, size.width, size.height));
        CGContextRelease(c);
        const uint8_t *p = px.bytes;
        double score = 0.0;
        for (size_t i = 0; i < side * side; i++) score += (double)p[i * 4 + 3] * p[i * 4 + 3];
        if (score > best_score) { best_score = score; best = px; }
    }
    NSMutableData *out = [NSMutableData dataWithLength:side * side];
    const uint8_t *p = best.bytes;
    uint8_t *q = out.mutableBytes;
    for (size_t i = 0; i < side * side; i++) q[i] = p[i * 4 + 3];
    return out;
}

// The scale of the display the palette is on.
float bloodcast_scale(void) {
    CGFloat s = g_root.window.backingScaleFactor;
    if (s <= 0.0) s = NSScreen.mainScreen.backingScaleFactor;
    return s > 0.0 ? (float)s : 1.0f;
}

// Draws one icon as straight-alpha sRGB RGBA in a square of `box` points at `scale`, and returns its
// side in pixels, or 0 when `name` has no icon.
//   kind 0: the icon of the app or file at path `name`
//   kind 1: icon `name` in white on a tile shaded from `top` to `bottom`
//   kind 2: icon `name` in colour `top`
uint64_t bloodcast_draw_icon(uint64_t kind, float box, float pt, float scale, uint32_t top, uint32_t bottom,
                             const uint8_t *name, size_t name_len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        size_t side = (size_t)lroundf(box * scale);
        if (side == 0 || side * side * 4 > cap) return 0;
        memset(out, 0, side * side * 4);
        NSString *n = [[NSString alloc] initWithBytes:name length:name_len encoding:NSUTF8StringEncoding];
        if (!n) return 0;
        if (kind == 2) {
            NSData *mask = icon_coverage(n, pt, scale, side);
            if (!mask) return 0;
            const uint8_t *m = mask.bytes;
            // Blood blends in linear light, where a half-covered pixel comes out too bright on a dark
            // panel. Bend the coverage so it lands where ordinary blending would put it.
            double ink = (0.2126 * ((top >> 16) & 255) + 0.7152 * ((top >> 8) & 255) + 0.0722 * (top & 255)) / 255.0;
            double back = 0.2, lb = to_linear(back), span = to_linear(ink) - lb;
            for (size_t i = 0; i < side * side; i++) {
                double a = m[i] / 255.0;
                if (span > 0.02) a = (to_linear(back + a * (ink - back)) - lb) / span;
                out[i * 4] = (top >> 16) & 255; out[i * 4 + 1] = (top >> 8) & 255; out[i * 4 + 2] = top & 255;
                out[i * 4 + 3] = (uint8_t)lround(a * 255.0);
            }
            return side;
        }
        CGContextRef c = bitmap(out, side);
        if (!c) return 0;
        if (kind == 0) {
            draw_image(c, [NSWorkspace.sharedWorkspace iconForFile:n.stringByResolvingSymlinksInPath], NSMakeRect(0, 0, side, side));
        } else {
            NSData *mask = icon_coverage(n, pt, scale, side);
            if (!mask) { CGContextRelease(c); return 0; }
            // App icons keep a margin of about a tenth, so the tile does too, in whole pixels.
            double inset = round(side * 3.0 / 32.0);
            NSRect tile = NSInsetRect(NSMakeRect(0, 0, side, side), inset, inset);
            NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:tile xRadius:tile.size.width * 0.235 yRadius:tile.size.width * 0.235];
            NSGraphicsContext *before = NSGraphicsContext.currentContext;
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
            [[[NSGradient alloc] initWithStartingColor:rgb_color(bottom) endingColor:rgb_color(top)] drawInBezierPath:shape angle:90.0];
            NSGraphicsContext.currentContext = before;
            const uint8_t *m = mask.bytes;
            for (size_t i = 0; i < side * side; i++) {
                for (int k = 0; k < 4; k++) out[i * 4 + k] = (uint8_t)(out[i * 4 + k] + (255 - out[i * 4 + k]) * m[i] / 255);
            }
        }
        CGContextRelease(c);
        for (size_t i = 0; i < side * side; i++) {
            uint8_t *p = out + i * 4;
            if (p[3] > 0 && p[3] < 255) for (int k = 0; k < 3; k++) p[k] = (uint8_t)MIN(255, (p[k] * 255 + p[3] / 2) / p[3]);
        }
        return side;
    }
}
