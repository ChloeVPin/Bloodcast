// Keeping an app in the Dock, or taking it out. macOS has no call for that: the list is in the Dock's settings, which it reads
// when it starts.
#import "shared.h"
#include <signal.h>
#include "dock.inc"

static NSString *const DOCK = @"com.apple.dock";
static NSString *const TILES = @"persistent-apps";

// The tiles, or nil when they can't be read. Nothing may be written then, or the Dock would lose what it has.
static NSArray *tiles_now(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)DOCK);
    id tiles = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)TILES, (__bridge CFStringRef)DOCK));
    return [tiles isKindOfClass:NSArray.class] ? tiles : nil;
}

// Writes those of the apps at `paths`, one in a line, that are kept in the Dock, in the same way. Returns the length.
uint64_t bloodcast_docked(const uint8_t *paths, size_t len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSArray *tiles = tiles_now();
        // To look for a name first is much quicker than to follow every link.
        NSMutableSet<NSString *> *names = [NSMutableSet set];
        for (id tile in tiles) { NSString *path = dock_path(tile); if (path) [names addObject:dock_spelt(path.lastPathComponent)]; }
        NSMutableArray<NSString *> *there = [NSMutableArray array];
        for (NSString *path in [bloodcast_text_of(paths, len) componentsSeparatedByString:@"\n"]) if ([names containsObject:dock_spelt(path.lastPathComponent)] && dock_has(tiles, path)) [there addObject:path];
        return bloodcast_put_text([there componentsJoinedByString:@"\n"], out, cap);
    }
}

// Keeps the app at `path` in the Dock, or with `keep` 0 takes it out. The Dock starts anew for that. Returns 1 when it worked.
uint64_t bloodcast_dock(uint64_t keep, const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSString *app = bloodcast_text_of(path, len);
        NSArray *tiles = tiles_now();
        // Who runs the Mac for others can lock the Dock.
        if (!tiles || !app.length || CFPreferencesGetAppBooleanValue(CFSTR("contents-immutable"), (__bridge CFStringRef)DOCK, NULL)) return 0;
        if (keep && ![NSFileManager.defaultManager fileExistsAtPath:app]) return 0;
        NSArray *next = keep ? dock_with(tiles, app) : dock_without(tiles, app);
        if (next.count == tiles.count) return 1;
        CFPreferencesSetAppValue((__bridge CFStringRef)TILES, (__bridge CFArrayRef)next, (__bridge CFStringRef)DOCK);
        if (!CFPreferencesAppSynchronize((__bridge CFStringRef)DOCK)) return 0;
        for (NSRunningApplication *dock in [NSRunningApplication runningApplicationsWithBundleIdentifier:DOCK]) kill(dock.processIdentifier, SIGTERM);
        return 1;
    }
}
