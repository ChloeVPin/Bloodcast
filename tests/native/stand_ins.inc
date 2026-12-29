// What settings_mac.m needs from the rest of the native code, without any of it.
NSString *bloodcast_text_of(const uint8_t *bytes, size_t len) { return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding] ?: @""; }
uint64_t bloodcast_put_text(NSString *text, uint8_t *out, size_t cap) {
    NSData *d = [text dataUsingEncoding:NSUTF8StringEncoding];
    if (d.length <= cap) memcpy(out, d.bytes, d.length);
    return d.length;
}
void bloodcast_wake_loop(void) {}
NSImage *bloodcast_icon_named(NSString *name) { return [NSImage imageWithSystemSymbolName:@"circle" accessibilityDescription:name]; }
void bloodcast_file_icon(NSString *path, CGFloat pt, CGFloat scale, void (^done)(NSImage *)) { (void)path, (void)pt, (void)scale; done(nil); }
NSWindow *bloodcast_palette_window(void) { return nil; }
NSRect bloodcast_palette_panel(void) { return NSZeroRect; }
float bloodcast_shade(bool light) { return light ? 0.62f : 0.22f; }
void bloodcast_see_through(int64_t much) { (void)much; }
NSScreen *bloodcast_pointed_screen(void) { return NSScreen.mainScreen; }
// Beside assets, as an executable that is not in an app.
const char *bloodcast_self_path(void) {
    static char path[4096];
    return realpath("package.blood", path);
}

// Nothing comes on the screen, and what would move is there at once.
static void nothing(id self, SEL name, ...) { (void)self, (void)name; }
static BOOL yes(id self, SEL name) { (void)self, (void)name; return YES; }
static void hide_windows(void) {
    for (NSString *name in @[@"addChildWindow:ordered:", @"orderFront:", @"orderFrontRegardless", @"makeKeyAndOrderFront:", @"orderWindow:relativeTo:"]) {
        SEL s = NSSelectorFromString(name);
        class_replaceMethod(NSWindow.class, s, (IMP)nothing, method_getTypeEncoding(class_getInstanceMethod(NSWindow.class, s)));
    }
    class_replaceMethod(object_getClass(NSWorkspace.sharedWorkspace), @selector(accessibilityDisplayShouldReduceMotion), (IMP)yes, "B@:");
}
