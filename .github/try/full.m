// full: an app that fills the screen, on a space of its own.   key CODE FLAGS: presses a key.   see NAME: what is on screen.
#import <AppKit/AppKit.h>
@interface D : NSObject <NSApplicationDelegate, NSWindowDelegate> @end
@implementation D { NSWindow *w; }
- (void)applicationDidFinishLaunching:(NSNotification *)n { w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 900, 600) styleMask:15 backing:2 defer:NO]; w.title = @"FULL"; w.delegate = self; w.backgroundColor = NSColor.systemTealColor; w.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary; [w makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES]; dispatch_after(dispatch_time(0, 1000000000), dispatch_get_main_queue(), ^{ [self->w toggleFullScreen:nil]; });
  static dispatch_source_t s; signal(SIGUSR1, SIG_IGN); s = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR1, 0, dispatch_get_main_queue()); dispatch_source_set_event_handler(s, ^{ [NSApp activateIgnoringOtherApps:YES]; [self->w makeKeyAndOrderFront:nil]; }); dispatch_resume(s); }
static void say(NSString *s) { [s writeToFile:@"full.state" atomically:YES encoding:4 error:nil]; }
- (void)windowWillEnterFullScreen:(NSNotification *)n { say(@"entering"); }
- (void)windowDidEnterFullScreen:(NSNotification *)n { say(@"in full screen"); }
- (void)windowDidFailToEnterFullScreen:(NSWindow *)x { say(@"failed"); }
- (void)windowDidExitFullScreen:(NSNotification *)n { say(@"left"); }
- (void)applicationDidChangeOcclusionState:(NSNotification *)n { [[NSString stringWithFormat:@"%d", (NSApp.occlusionState & NSApplicationOcclusionStateVisible) != 0] writeToFile:@"full.seen" atomically:YES encoding:4 error:nil]; }
@end
int main(int c, char **v) { @autoreleasepool {
    if (c > 3 && !strcmp(v[1], "key")) { for (int d = 1; d >= 0; d--) { CGEventRef e = CGEventCreateKeyboardEvent(NULL, atoi(v[2]), d); CGEventSetFlags(e, strtoull(v[3], 0, 0)); CGEventPost(kCGHIDEventTap, e); usleep(60000); } return 0; }
    if (c > 2 && !strcmp(v[1], "menu")) { // menu TITLE: chooses that row in the menu of Bloodcast's icon in the menu bar
        pid_t pid = 0; for (NSRunningApplication *r in NSWorkspace.sharedWorkspace.runningApplications) if ([r.bundleIdentifier isEqual:@"io.github.chloevpin.bloodcast"]) pid = r.processIdentifier;
        AXUIElementRef app = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(app, 1.0); CFTypeRef bar = NULL, kids = NULL;
        AXError e = AXUIElementCopyAttributeValue(app, CFSTR("AXExtrasMenuBar"), &bar); if (bar) AXUIElementCopyAttributeValue(bar, kAXChildrenAttribute, &kids);
        NSArray *items = CFBridgingRelease(kids); printf("menu: pid %d trusted %d error %d items %lu\n", pid, AXIsProcessTrusted(), e, (unsigned long)items.count); if (!items.count) return 1;
        AXUIElementRef icon = (__bridge AXUIElementRef)items[0]; AXUIElementPerformAction(icon, kAXPressAction); usleep(700000);
        CFTypeRef menus = NULL; AXUIElementCopyAttributeValue(icon, kAXChildrenAttribute, &menus); NSArray *m = CFBridgingRelease(menus); if (!m.count) { puts("no menu"); return 1; }
        CFTypeRef rows = NULL; AXUIElementCopyAttributeValue((__bridge AXUIElementRef)m[0], kAXChildrenAttribute, &rows);
        for (id r in (NSArray *)CFBridgingRelease(rows)) { CFTypeRef s = NULL; AXUIElementCopyAttributeValue((__bridge AXUIElementRef)r, kAXTitleAttribute, &s); NSString *n = CFBridgingRelease(s); if ([n hasPrefix:@(v[2])]) { printf("chose %s\n", n.UTF8String); AXUIElementPerformAction((__bridge AXUIElementRef)r, kAXPressAction); return 0; } }
        puts("no such row"); return 1; }
    if (c > 2 && !strcmp(v[1], "see")) { NSString *what = @(v[2]); bool full = false, ours = false; NSArray *l = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, 0));
        for (NSDictionary *i in l) { NSString *o = i[(id)kCGWindowOwnerName]; CGRect r; CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)i[(id)kCGWindowBounds], &r); if ([o isEqual:@"full"] && r.size.width > 1000) full = true; if ([o caseInsensitiveCompare:@"bloodcast"] == 0 && r.size.width > 300) ours = true; if ([o caseInsensitiveCompare:@"bloodcast"] == 0 && r.size.width > 300) printf("      %s %.0fx%.0f\n", [i[(id)kCGWindowLayer] intValue] ? "palette" : "SETTINGS", r.size.width, r.size.height); }
        NSString *st = [NSString stringWithContentsOfFile:@"full.state" encoding:4 error:nil], *vis = [NSString stringWithContentsOfFile:@"full.seen" encoding:4 error:nil]; printf("%-34s [app says: %s, visible %s] full-screen app on screen: %d, Bloodcast on screen: %d, in front: %s\n", what.UTF8String, (st ?: @"-").UTF8String, (vis ?: @"-").UTF8String, full, ours, NSWorkspace.sharedWorkspace.frontmostApplication.localizedName.UTF8String); return 0; }
    static D *d; [NSApplication sharedApplication]; [NSApp setActivationPolicy:0]; d = [D new]; NSApp.delegate = d; [NSApp run];
} }
