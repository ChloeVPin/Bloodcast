// Checks the Settings window: that all of it is in a new language at once, and that no menu is larger than it may be. It takes
// the folder that `scripts/texts.py pack` wrote, and shows no window. With a second folder it leaves pictures there.
#include "../../native/mac/settings_mac.m"
#import <objc/runtime.h>
static void bloodcast_words_changed(void);
#include "../../native/words.inc"
#include "../../native/mac/direction.inc"
#include "stand_ins.inc"

static int g_failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    g_failed += !ok;
}

// As tongue.blood does.
static NSString *g_folder;
// Whether the languages have one with a name that has no end.
static BOOL g_long;
static void speak(NSString *code) {
    NSString *(^read)(NSString *) = ^(NSString *name) { return [NSString stringWithContentsOfFile:[g_folder stringByAppendingPathComponent:name] encoding:NSUTF8StringEncoding error:nil]; };
    NSMutableString *words = [NSMutableString string];
    if (code.length) {
        NSArray *texts = [read(@"texts") componentsSeparatedByString:@"\n"], *said = [read(code) componentsSeparatedByString:@"\n"];
        for (NSUInteger i = 0; i + 1 < said.count && i < texts.count; i++) {
            NSArray *key = [texts[i] componentsSeparatedByString:@"\t"];
            if (key.count == 2 && [said[i + 1] length]) [words appendFormat:@"%@\t%@\n", key[1], said[i + 1]];
        }
    }
    NSData *all = [words dataUsingEncoding:NSUTF8StringEncoding];
    bloodcast_words(all.bytes, all.length, [@[@"ar", @"he", @"fa", @"ur"] containsObject:code], (const uint8_t *)code.UTF8String, strlen(code.UTF8String));
}

// The languages by their own names, as `form` lists them.
static NSArray<NSArray<NSString *> *> *languages(void) {
    NSMutableArray *out = [NSMutableArray arrayWithObjects:@[@"auto", W(@"Same as the system")], @[@"en", @"English"], nil];
    for (NSString *line in [[NSString stringWithContentsOfFile:[g_folder stringByAppendingPathComponent:@"languages"] encoding:NSUTF8StringEncoding error:nil] componentsSeparatedByString:@"\n"]) {
        NSArray *l = [line componentsSeparatedByString:@"\t"];
        if (l.count == 2) [out addObject:l];
    }
    if (g_long) [out addObject:@[@"long", [@"" stringByPaddingToLength:200 withString:@"Long " startingAtIndex:0]]];
    return out;
}

// What settings.blood writes for the page General, or for Shortcuts.
static NSString *form(BOOL shortcuts, NSString *language) {
    NSMutableString *s = [NSMutableString stringWithFormat:@"W\t%d\t\t\t\t0\t0\t\t%@\t%d\t\t0\n", shortcuts, shortcuts ? W(@"Shortcuts") : W(@"General"), shortcuts];
    [s appendFormat:@"S\t%@\tsettings\nS\t%@\tkeyboard\nS\t%@\tinfo\n", W(@"General"), W(@"Shortcuts"), W(@"About")];
    if (shortcuts) {
        for (NSString *n in @[@"All", @"Commands", @"Apps"]) [s appendFormat:@"N\t%@\n", W(n)];
        [s appendFormat:@"B\tcmd:trash\t%@\t%@\t\t\t\t\n", W(@"Empty Trash"), W(@"Command")];
        return s;
    }
    [s appendFormat:@"G\t\t\nR\tlogin\t%@\t\t0\nC\tswitch\tlogin\t1\n", W(@"Open at login")];
    [s appendFormat:@"R\tlanguage\t%@\t\t0\nC\tchoose\tlanguage\t%@", W(@"Language"), language];
    for (NSArray *l in languages()) [s appendFormat:@"\t%@\t%@", l[0], l[1]];
    [s appendFormat:@"\nR\tclipboard\t%@\t%@\t0\nC\tswitch\tclipboard\t1\n", W(@"Clipboard history"), W(@"Never saved to disk")];
    return s;
}

// All that can be read in `v`.
static void read_view(NSView *v, NSMutableArray<NSString *> *out) {
    if ([v isKindOfClass:NSPopUpButton.class]) [out addObjectsFromArray:((NSPopUpButton *)v).itemTitles];
    else if ([v isKindOfClass:NSTextField.class]) { NSTextField *f = (NSTextField *)v; [out addObjectsFromArray:@[f.stringValue, f.placeholderString ?: @""]]; }
    if (v.accessibilityLabel) [out addObject:v.accessibilityLabel];
    for (NSView *x in v.subviews) read_view(x, out);
}
static NSArray<NSString *> *read_window(void) {
    NSMutableArray *out = [NSMutableArray array];
    [g_settings.window.contentView layoutSubtreeIfNeeded];
    read_view(g_settings.window.contentView, out);
    return out;
}

static void picture(NSView *v, NSString *name) {
    if (NSProcessInfo.processInfo.arguments.count < 3) return;
    NSBitmapImageRep *i = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
    [v cacheDisplayInRect:v.bounds toBitmapImageRep:i];
    [[i representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[NSProcessInfo.processInfo.arguments[2] stringByAppendingPathComponent:name] atomically:YES];
}

static void show_text(NSString *text) {
    NSData *d = [text dataUsingEncoding:NSUTF8StringEncoding];
    bloodcast_form_show(d.bytes, d.length);
}
static void show(BOOL shortcuts, NSString *language) { show_text(form(shortcuts, language)); }

// The texts of `code` for what stays in the window and for what comes from settings.blood.
static void all_in(NSString *code, NSString *what) {
    static const char *kept[] = {"Search", "Search settings", "Find an app, command or action", "Show", "Pages", "Aliases and shortcuts", "General", "Shortcuts"};
    for (int page = 0; page < 2; page++) {
        show(page, code.length ? code : @"en");
        NSArray<NSString *> *now = read_window();
        NSMutableArray *want = [NSMutableArray array], *not = [NSMutableArray array];
        for (size_t i = 0; i < sizeof kept / sizeof *kept; i++) [want addObject:W(@(kept[i]))];
        [want addObjectsFromArray:page ? @[W(@"All"), W(@"Commands"), W(@"Apps"), W(@"Empty Trash")] : @[W(@"Open at login"), W(@"Language"), W(@"Clipboard history"), W(@"Never saved to disk"), W(@"Same as the system")]];
        for (NSString *w in want) if (![now containsObject:w]) [not addObject:w];
        check(!not.count, [NSString stringWithFormat:@"%@, %@: %@", what, page ? @"Shortcuts" : @"General", not.count ? [@"missing " stringByAppendingString:[not componentsJoinedByString:@", "]] : @"all of it"]);
        check([g_settings.window.title isEqual:page ? W(@"Shortcuts") : W(@"General")], @"  and its title");
        NSView *all = g_settings.window.contentView, *button = page ? g_settings.shown : g_settings.controls[@"choose:language"];
        BOOL side = NSMinX([all convertRect:g_settings.side.bounds fromView:g_settings.side]) > NSMidX(all.bounds), end = NSMidX([all convertRect:button.bounds fromView:button]) < NSMidX(all.bounds);
        NSButton *shut = [g_settings.window standardWindowButton:NSWindowCloseButton];
        side = side && bloodcast_from_right() ? NSMidX([shut.superview convertRect:shut.frame toView:nil]) > NSMidX(all.bounds) : side;
        check(side == bloodcast_from_right() && end == bloodcast_from_right(), bloodcast_from_right() ? @"  and it starts from the right" : @"  and it starts from the left");
        picture(all, [NSString stringWithFormat:@"%@-%@.png", code.length ? code : @"en", page ? @"shortcuts" : @"general"]);
    }
    show(NO, code.length ? code : @"en");
}

static void menus(void) {
    // Every screen there is, and buttons in any place on it.
    NSArray *screens = @[[NSValue valueWithRect:NSMakeRect(0, 0, 1470, 890)], [NSValue valueWithRect:NSMakeRect(-1920, 200, 1920, 1055)], [NSValue valueWithRect:NSMakeRect(0, 60, 1024, 640)], [NSValue valueWithRect:NSMakeRect(0, 0, 280, 240)]];
    BOOL in = YES, small = YES, beside = YES;
    for (NSValue *s in screens) for (int rtl = 0; rtl < 2; rtl++) for (CGFloat x = 0; x < 1; x += 0.05) for (CGFloat y = 0; y < 1; y += 0.05) for (int n = 1; n < 80; n += 13) {
        NSRect room = s.rectValue, at = NSMakeRect(room.origin.x + x * room.size.width, room.origin.y + y * room.size.height, 120, 24), m = menu_place(at, NSMakeSize(100 + n * 9, n * kLine + 2 * kPad), room, rtl);
        in &= NSContainsRect(room, m);
        small &= m.size.height <= kTallest && m.size.width <= kMenuWidest;
        beside &= m.size.height > 7 * kLine || NSIntersectsRect(NSInsetRect(at, -9, -9), m) || !NSContainsRect(NSInsetRect(room, 8, 8), at);
    }
    check(in, @"a menu stays on the screen, wherever its button is");
    check(small, @"and is no larger than it may be");
    check(beside, @"and is at its button");
}

static NSEvent *key(unichar c) {
    NSString *k = [NSString stringWithCharacters:&c length:1];
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:k charactersIgnoringModifiers:k isARepeat:NO keyCode:0];
}
// Whether line `i` of the open menu is in sight, in full.
static BOOL in_sight(NSInteger i) {
    BloodcastMenu *m = g_menu;
    NSRect r = [m.clip convertRect:m.lines[(NSUInteger)i].frame fromView:m.sheet];
    return NSMinY(r) >= 0 && NSMaxY(r) <= NSMaxY(m.clip.bounds);
}

static void picker(NSString *code) {
    speak(code);
    show(NO, code);
    [g_settings.window.contentView layoutSubtreeIfNeeded];
    BloodcastPopup *b = (BloodcastPopup *)g_settings.controls[@"choose:language"];
    NSInteger n = b.numberOfItems, now = b.indexOfSelectedItem;
    check(n > 45 && b.frame.size.width <= kButtonWidest, [NSString stringWithFormat:@"%@: the button of %ld languages is %.0f wide", code, (long)n, b.frame.size.width]);
    [b unfold];
    BloodcastMenu *m = g_menu;
    NSRect room = (b.window.screen ?: NSScreen.mainScreen).visibleFrame, at = [m.panel convertRectToScreen:m.to];
    check(NSContainsRect(room, at) && at.size.height <= kTallest && at.size.width <= kMenuWidest, [NSString stringWithFormat:@"its menu is on the screen, %.0f by %.0f", at.size.width, at.size.height]);
    check(in_sight(now) && m.sel == now, @"and starts at the language there is");
    picture(m.panel.contentView, [NSString stringWithFormat:@"%@-menu.png", code]);
    [m see:key(NSHomeFunctionKey)];
    check(in_sight(0) && m.sel == 0 && m.above == 0 && [m.lines[0].accessibilityLabel isEqual:W(@"Same as the system")], [@"Home leads to the first: " stringByAppendingString:m.lines[0].accessibilityLabel]);
    picture(m.panel.contentView, [NSString stringWithFormat:@"%@-menu-top.png", code]);
    BOOL all = YES;
    for (NSInteger i = 1; i < n; i++) { [m see:key(NSDownArrowFunctionKey)]; all &= m.sel == i && in_sight(i); }
    check(all, @"the arrow keys lead to every one, always in sight");
    for (NSInteger i = n - 2; i >= 0; i--) { [m see:key(NSUpArrowFunctionKey)]; all &= m.sel == i && in_sight(i); }
    check(all, @"and back");
    NSInteger pages = 0;
    while (m.sel < n - 1 && pages < 99) { NSInteger was = m.sel; [m see:key(NSPageDownFunctionKey)]; all &= in_sight(m.sel) && m.sel > was; pages++; }
    check(all && pages > 3 && pages < 10, [NSString stringWithFormat:@"%ld pages lead to the end", (long)pages]);
    [m see:key(NSHomeFunctionKey)];
    CGEventRef wheel = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitPixel, 1, -200);
    [m see:[NSEvent eventWithCGEvent:wheel]];
    CFRelease(wheel);
    check(m.above > 0, [NSString stringWithFormat:@"the wheel scrolls it by %.0f", m.above]);
    [m scroll_by:1e6];
    check(fabs(m.above + m.to.size.height - m.tall) < 1 && in_sight(n - 1), @"but not past the end");
    NSInteger under = [m row_at:NSMakePoint(NSMidX(m.to), NSMinY(m.to) + kPad + kLine / 2)];
    check(under == n - 1 && [m row_at:NSMakePoint(NSMidX(m.to), NSMinY(m.to) - 20)] == -1 && [m row_at:NSMakePoint(NSMidX(m.to), NSMaxY(m.to) + 20)] == -1, @"a click takes the line that is there, and none that is out of sight");
    [m scroll_by:-1e6];
    // The first is the one that nobody could reach.
    [g_events removeAllObjects];
    [m take:[m row_at:NSMakePoint(NSMidX(m.to), NSMaxY(m.to) - kPad - kLine / 2)]];
    check([g_events isEqual:@[@"language\tauto"]] && !g_menu && b.alphaValue == 1, @"a click on the first chooses it");
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) return 2;
        g_folder = @(argv[1]);
        [NSApplication sharedApplication];
        hide_windows();
        speak(@"");
        g_settings = [BloodcastSettings new];
        [g_settings build];
        all_in(@"", @"in English");
        for (NSString *code in @[@"zh-Hans", @"he", @"zh-Hans", @"zh-Hant", @"zh-HK", @"zh-Hans", @"de", @""]) { speak(code); all_in(code, code.length ? [@"now in " stringByAppendingString:code] : @"in English again"); }
        // The open page is told anew before anyone goes to another.
        show(NO, @"en");
        speak(@"zh-Hans");
        show(NO, @"zh-Hans");
        check([read_window() containsObject:@"语言"] && ![read_window() containsObject:@"Language"], @"General is in Simplified Chinese without leaving it");
        // What is looked for can be there in one language only.
        show(YES, @"zh-Hans");
        speak(@"");
        show(NO, @"en");
        NSMutableArray *none = [NSMutableArray array];
        for (NSString *l in [form(YES, @"en") componentsSeparatedByString:@"\n"]) if (![l hasPrefix:@"B"]) [none addObject:l];
        show_text([none componentsJoinedByString:@"\n"]);
        check(g_settings.table.numberOfRows == 0, @"a table that is empty in the new language is empty");
        menus();
        for (NSString *code in @[@"zh-Hans", @"he"]) picker(code);
        // Another name for a page that has the same rows.
        g_long = YES;
        picker(@"zh-Hans");
    }
    return g_failed != 0;
}
