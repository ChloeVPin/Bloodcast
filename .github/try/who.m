// Notes who gives and takes the keyboard and the front, between the lines of the self-check.
#import <AppKit/AppKit.h>
static void note(NSString *what, BOOL stack) {
    NSWindow *k = NSApp.keyWindow;
    fprintf(stderr, "   %.3f %s | key %s, active %d, front %s\n", NSProcessInfo.processInfo.systemUptime, what.UTF8String, k ? NSStringFromClass(k.class).UTF8String : "-", NSApp.active, NSWorkspace.sharedWorkspace.frontmostApplication.localizedName.UTF8String);
    if (!stack) return;
    NSArray *s = NSThread.callStackSymbols;
    for (NSUInteger i = 4; i < s.count && i < 24; i++) { NSString *l = s[i]; if ([l containsString:@"CoreFoundation"] || [l containsString:@"Foundation "]) continue; fprintf(stderr, "        %s\n", [[l substringFromIndex:4] stringByReplacingOccurrencesOfString:@"  " withString:@""].UTF8String); }
}
__attribute__((constructor)) static void go(void) {
    NSNotificationCenter *c = NSNotificationCenter.defaultCenter;
    for (NSString *n in @[NSWindowDidResignKeyNotification, NSWindowDidBecomeKeyNotification]) [c addObserverForName:n object:nil queue:nil usingBlock:^(NSNotification *x) { NSWindow *w = x.object; note([NSString stringWithFormat:@"%@ %@ '%@'", [n substringFromIndex:8], NSStringFromClass(w.class), w.title], n == NSWindowDidResignKeyNotification); }];
    for (NSString *n in @[NSApplicationDidResignActiveNotification, NSApplicationDidBecomeActiveNotification, NSApplicationDidHideNotification, NSApplicationDidUnhideNotification]) [c addObserverForName:n object:nil queue:nil usingBlock:^(NSNotification *x) { note([n substringFromIndex:13], NO); }];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:nil usingBlock:^(NSNotification *x) { note([@"front goes to " stringByAppendingString:[x.userInfo[NSWorkspaceApplicationKey] localizedName] ?: @"?"], NO); }];
}
