// full: an app that fills the screen, on a space of its own.   key CODE FLAGS: presses a key.   see NAME: what is on screen.
#import <AppKit/AppKit.h>
@interface D : NSObject <NSApplicationDelegate> @end
@implementation D { NSWindow *w; }
- (void)applicationDidFinishLaunching:(NSNotification *)n { w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 900, 600) styleMask:15 backing:2 defer:NO]; w.title = @"FULL"; w.backgroundColor = NSColor.systemTealColor; w.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary; [w makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES]; dispatch_after(dispatch_time(0, 1000000000), dispatch_get_main_queue(), ^{ [self->w toggleFullScreen:nil]; });
  static dispatch_source_t s; signal(SIGUSR1, SIG_IGN); s = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR1, 0, dispatch_get_main_queue()); dispatch_source_set_event_handler(s, ^{ [NSApp activateIgnoringOtherApps:YES]; [self->w makeKeyAndOrderFront:nil]; }); dispatch_resume(s); }
@end
int main(int c, char **v) { @autoreleasepool {
    if (c > 3 && !strcmp(v[1], "key")) { for (int d = 1; d >= 0; d--) { CGEventRef e = CGEventCreateKeyboardEvent(NULL, atoi(v[2]), d); CGEventSetFlags(e, strtoull(v[3], 0, 0)); CGEventPost(kCGHIDEventTap, e); usleep(60000); } return 0; }
    if (c > 2 && !strcmp(v[1], "see")) { NSString *what = @(v[2]); bool full = false, ours = false; NSArray *l = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, 0));
        for (NSDictionary *i in l) { NSString *o = i[(id)kCGWindowOwnerName]; CGRect r; CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)i[(id)kCGWindowBounds], &r); if ([o isEqual:@"full"] && r.size.width > 1000) full = true; if ([o caseInsensitiveCompare:@"bloodcast"] == 0 && r.size.width > 300) ours = true; }
        printf("%-44s full-screen app on screen: %d, Bloodcast on screen: %d, in front: %s\n", what.UTF8String, full, ours, NSWorkspace.sharedWorkspace.frontmostApplication.localizedName.UTF8String); return 0; }
    static D *d; [NSApplication sharedApplication]; [NSApp setActivationPolicy:0]; d = [D new]; NSApp.delegate = d; [NSApp run];
} }
