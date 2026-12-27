// Tries ways to keep Bloodcast over a full-screen app while Settings is open. TRY holds letters:
// a: Settings may be on a full-screen space.  o: Settings steps aside while the palette is over another space.
// d: wait a moment after the change of kind of app.  n: the palette comes without asking to be the active app first.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
static bool on(char c) { const char *t = getenv("TRY"); return t && strchr(t, c); }
static NSWindow *settings(void) { for (NSWindow *w in NSApp.windows) if ([(id)w.delegate isKindOfClass:NSClassFromString(@"BloodcastSettings")]) return w; return nil; }
static __weak NSWindow *aside;
static void swap(Class c, SEL s, id (^make)(IMP)) { Method m = class_getInstanceMethod(c, s); IMP old = method_getImplementation(m); IMP new = imp_implementationWithBlock(make(old)); if (!class_addMethod(c, s, new, method_getTypeEncoding(m))) method_setImplementation(m, new); }
__attribute__((constructor)) static void go(void) {
    swap(NSWindow.class, @selector(setCollectionBehavior:), (id (^)(IMP))^(IMP old) { return (id)^(NSWindow *w, NSUInteger b) { if (on('a') && b == (NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenNone)) b = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary; ((void (*)(id, SEL, NSUInteger))old)(w, @selector(setCollectionBehavior:), b); }; });
    swap(NSWindow.class, @selector(makeKeyAndOrderFront:), (id (^)(IMP))^(IMP old) { return (id)^(NSWindow *w, id x) {
        NSWindow *s = settings();
        fprintf(stderr, "front %s; settings visible %d, on this space %d; policy %ld active %d\n", w.title.UTF8String, s.visible, s.onActiveSpace, (long)NSApp.activationPolicy, NSApp.active);
        if (on('o') && w.level > 0 && s.visible && !s.onActiveSpace) { aside = s; [s orderOut:nil]; }
        ((void (*)(id, SEL, id))old)(w, @selector(makeKeyAndOrderFront:), x); }; });
    swap(NSWindow.class, @selector(orderOut:), (id (^)(IMP))^(IMP old) { return (id)^(NSWindow *w, id x) {
        ((void (*)(id, SEL, id))old)(w, @selector(orderOut:), x);
        if (on('o') && w.level > 0 && aside) { NSWindow *s = aside; aside = nil; dispatch_after(dispatch_time(0, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [s orderBack:nil]; fprintf(stderr, "settings back: visible %d, on this space %d\n", s.visible, s.onActiveSpace); }); } }; });
    swap(NSApplication.class, @selector(setActivationPolicy:), (id (^)(IMP))^(IMP old) { return (id)^BOOL(NSApplication *a, NSInteger p) { BOOL ok = ((BOOL (*)(id, SEL, NSInteger))old)(a, @selector(setActivationPolicy:), p); if (on('d') && settings().visible) CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.15, false); return ok; }; });
}
