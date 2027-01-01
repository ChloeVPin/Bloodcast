#import <AppKit/AppKit.h>

static BOOL onDesktop(pid_t pid) {
    if (NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == pid) return YES;
    NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID));
    if (!windows) return YES;
    for (NSDictionary *window in windows)
        if ([window[(__bridge NSString *)kCGWindowOwnerPID] intValue] == pid) return YES;
    return NO;
}

// The desktop shows through the panel. Composite in sRGB before measuring relative luminance.
static CGFloat linear(CGFloat value) {
    return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4);
}

static CGFloat luminance(NSBitmapImageRep *image, NSInteger x, NSInteger y, CGFloat desktop) {
    // The PNG has sRGB samples. AppKit can label them generic RGB, so use the values as written.
    NSColor *color = [image colorAtX:x y:y];
    CGFloat a = color.alphaComponent, behind = (1 - a) * desktop;
    return 0.2126 * linear(a * color.redComponent + behind) +
           0.7152 * linear(a * color.greenComponent + behind) +
           0.0722 * linear(a * color.blueComponent + behind);
}

// Use the ink inside the strokes, not their antialiased edges.
static BOOL readable(NSBitmapImageRep *image, CGFloat desktop, const char *name, NSRect area, NSPoint background) {
    CGFloat paper = luminance(image, background.x, background.y, desktop) + 0.05, best = 1;
    for (NSInteger y = NSMinY(area); y < NSMaxY(area); y++)
        for (NSInteger x = NSMinX(area); x < NSMaxX(area); x++) {
            CGFloat ink = luminance(image, x, y, desktop) + 0.05;
            best = fmax(best, fmax(ink / paper, paper / ink));
        }
    if (best >= 4.5) return YES;
    fprintf(stderr, "%s contrast on %s: %.3f:1, expected at least 4.5:1\n", name, desktop ? "white" : "black", best);
    return NO;
}

// The same blank space in a row before and after the pointer moves away.
static BOOL visibleSelection(NSBitmapImageRep *selected, NSBitmapImageRep *plain, NSInteger x, NSInteger y,
                             CGFloat desktop, BOOL light, const char *name) {
    CGFloat a = luminance(selected, x, y, desktop), b = luminance(plain, x, y, desktop);
    CGFloat delta = (light ? 1 : -1) * (pow(b, 1 / 2.2) - pow(a, 1 / 2.2));
    if (delta >= (light ? 0.10 : 0.08)) return YES;
    fprintf(stderr, "%s selection too faint on %s: %.3f\n", name, desktop ? "white" : "black", delta);
    return NO;
}

static BOOL checkFrames(NSString *dir) {
    NSArray *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil];
    // The self-check itself fails when one of them can't be saved.
    if (names.count < 40) {
        fprintf(stderr, "Only %lu UI frames\n", (unsigned long)names.count);
        return NO;
    }
    NSBitmapImageRep *initial = nil, *pointed = nil, *actions = nil, *moved = nil;
    NSData *previous = nil;
    for (NSString *name in [names sortedArrayUsingSelector:@selector(compare:)]) @autoreleasepool {
        NSData *bytes = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:name]];
        if ([bytes isEqual:previous]) {
            fprintf(stderr, "Unchanged frame: %s\n", name.UTF8String);
            return NO;
        }
        previous = bytes;
        NSBitmapImageRep *image = bytes ? [NSBitmapImageRep imageRepWithData:bytes] : nil;
        if (![name.pathExtension isEqual:@"png"] || [name hasSuffix:@"-window.png"] ||
            image.samplesPerPixel < 1 || image.samplesPerPixel > 5 ||
            image.pixelsWide != 1520 || image.pixelsHigh != 1000) {
            fprintf(stderr, "Missing or wrong-sized Retina frame: %s\n", name.UTF8String);
            return NO;
        }
        if ([name isEqual:@"01-initial.png"]) initial = image;
        if ([name isEqual:@"01-pointed.png"]) pointed = image;
        if ([name isEqual:@"07-actions.png"]) actions = image;
        if ([name isEqual:@"08-pointed.png"]) moved = image;
        // An empty Metal target can still be a valid PNG.
        NSUInteger first[5], pixel[5];
        [image getPixel:first atX:0 y:0];
        BOOL content = NO;
        for (NSInteger y = 0; y < image.pixelsHigh && !content; y += 16) {
            for (NSInteger x = 0; x < image.pixelsWide; x += 16) {
                [image getPixel:pixel atX:x y:y];
                if (memcmp(first, pixel, image.samplesPerPixel * sizeof(NSUInteger))) {
                    content = YES;
                    break;
                }
            }
        }
        if (!content) {
            fprintf(stderr, "Blank frame: %s\n", name.UTF8String);
            return NO;
        }
    }
    // Translated guide pictures place the labels and shortcuts elsewhere.
    NSString *language = NSProcessInfo.processInfo.environment[@"BLOODCAST_LANGUAGE"];
    if (language.length && ![language isEqual:@"en"]) {
        fprintf(stderr, "Skipping English contrast samples for %s\n", language.UTF8String);
        return YES;
    }
    if (!initial || !pointed || !actions || !moved) {
        fprintf(stderr, "Missing frames for contrast checks\n");
        return NO;
    }
    BOOL light = [NSProcessInfo.processInfo.environment[@"BLOODCAST_LIGHT"] isEqual:@"1"];
    BOOL ok = YES;
    for (int desktop = 0; desktop <= 1; desktop++) @autoreleasepool {
        ok &= visibleSelection(initial, pointed, 800, 200, desktop, light, "Result");
        ok &= visibleSelection(actions, moved, 1250, 265, desktop, light, "Action");
        ok &= readable(initial, desktop, "Search hint", NSMakeRect(150, 30, 400, 55), NSMakePoint(800, 50));
        ok &= readable(initial, desktop, "Section", NSMakeRect(45, 122, 200, 40), NSMakePoint(800, 140));
        ok &= readable(initial, desktop, "Clipboard shortcut", NSMakeRect(1372, 342, 22, 23), NSMakePoint(1383, 340));
    }
    return ok;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 3) return 2;
        NSTask *task = [NSTask new];
        task.executableURL = [NSURL fileURLWithPath:@(argv[1])];
        NSError *error;
        if (![task launchAndReturnError:&error]) {
            fprintf(stderr, "%s\n", error.localizedDescription.UTF8String);
            return 1;
        }
        double deadline = NSProcessInfo.processInfo.systemUptime + 90;
        while (task.running) @autoreleasepool {
            BOOL timeout = NSProcessInfo.processInfo.systemUptime >= deadline;
            if (timeout || onDesktop(task.processIdentifier)) {
                fprintf(stderr, "%s\n", timeout ? "UI test timed out" : "Cannot confirm a hidden, inactive test process");
                kill(task.processIdentifier, SIGKILL);
                [task waitUntilExit];
                return 1;
            }
            [NSThread sleepForTimeInterval:0.05];
        }
        [task waitUntilExit];
        if (task.terminationStatus || !checkFrames(@(argv[2]))) return 1;
        puts("Verified 17 rendered frames without a visible test window or focus change to Bloodcast.");
        return 0;
    }
}
