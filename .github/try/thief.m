// thief MS: takes the keyboard without becoming the front app, as Spotlight does, for that long.
#import <AppKit/AppKit.h>
@interface P : NSPanel @end
@implementation P - (BOOL)canBecomeKeyWindow { return YES; } @end
int main(int c, char **v) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    P *p = [[P alloc] initWithContentRect:NSMakeRect(300, 500, 600, 60) styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    p.level = NSStatusWindowLevel + 1; [p makeKeyAndOrderFront:nil];
    dispatch_after(dispatch_time(0, atoi(v[1]) * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ printf("   thief: had the keyboard %d\n", p.keyWindow); [p orderOut:nil]; exit(0); });
    [NSApp run]; } return 0; }
