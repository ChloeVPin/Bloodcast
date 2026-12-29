// Only enabled keyboard sources that macOS allows the user to select.
static NSArray *keyboard_sources(void) {
    NSDictionary *filter = @{
        (__bridge NSString *)kTISPropertyInputSourceCategory: (__bridge NSString *)kTISCategoryKeyboardInputSource,
        (__bridge NSString *)kTISPropertyInputSourceIsSelectCapable: @YES,
        (__bridge NSString *)kTISPropertyInputSourceIsEnabled: @YES
    };
    return CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)filter, false));
}

static NSString *source_property(id source, CFStringRef key) {
    return source ? (__bridge NSString *)TISGetInputSourceProperty((__bridge TISInputSourceRef)source, key) : nil;
}

static NSString *source_id(id source) {
    return source_property(source, kTISPropertyInputSourceID);
}

uint64_t bloodcast_input_sources(uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSMutableString *list = [NSMutableString string];
        for (id source in keyboard_sources()) {
            NSString *key = source_id(source);
            NSString *label = source_property(source, kTISPropertyLocalizedName);
            if (key.length && label.length) [list appendFormat:@"%@\t%@\n", key, label];
        }
        return bloodcast_put_text(list, out, cap);
    }
}

// Capture the source before activation. macOS can switch it when a window takes focus.
static id previous_source;
static NSString *requested_source, *selected_source;

// What a start after a crash needs to give the source back: the one selected here, the one before, and when.
static NSString *const LEFT_SOURCE = @"InputSourceToRestore";
// Later than this, in seconds, the user has settled on a source themselves.
static const NSTimeInterval LEFT_FOR = 3600;

static id source_named(NSString *name) {
    for (id source in keyboard_sources()) if ([source_id(source) isEqualToString:name]) return source;
    return nil;
}

void bloodcast_recover_input(void) {
    NSArray *left = [NSUserDefaults.standardUserDefaults stringArrayForKey:LEFT_SOURCE];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:LEFT_SOURCE];
    if (left.count != 3) return;
    NSTimeInterval age = NSDate.date.timeIntervalSince1970 - [left[2] doubleValue];
    id current = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
    if (age < 0 || age > LEFT_FOR || ![source_id(current) isEqualToString:left[0]]) return;
    id before = source_named(left[1]);
    if (before) TISSelectInputSource((__bridge TISInputSourceRef)before);
}

void bloodcast_prepare_input(const uint8_t *bytes, size_t length) {
    if (previous_source) return;
    previous_source = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
    if (previous_source) requested_source = bloodcast_text_of(bytes, length);
}

void bloodcast_focus_input(void) {
    if (!requested_source || !bloodcast_palette_window().isKeyWindow || !NSApp.active) return;
    NSString *request = requested_source;
    requested_source = nil;
    id target = nil;
    if ([request isEqualToString:@"latin"]) {
        target = CFBridgingRelease(TISCopyCurrentASCIICapableKeyboardInputSource());
    } else target = source_named(request);
    if (!target) return;
    id current = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
    if (current && ![source_id(target) isEqualToString:source_id(current)] &&
        TISSelectInputSource((__bridge TISInputSourceRef)target) == noErr) {
        selected_source = source_id(target);
        NSString *before = source_id(previous_source);
        NSString *now = [NSString stringWithFormat:@"%.0f", NSDate.date.timeIntervalSince1970];
        if (before && ![before isEqualToString:selected_source])
            [NSUserDefaults.standardUserDefaults setObject:@[selected_source, before, now] forKey:LEFT_SOURCE];
    }
}

void bloodcast_restore_input(void) {
    if (!previous_source) return;
    // Leave a manual change or another app's own source alone.
    if (selected_source && ![selected_source isEqualToString:source_id(previous_source)]) {
        id current = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
        if ([source_id(current) isEqualToString:selected_source])
            TISSelectInputSource((__bridge TISInputSourceRef)previous_source);
    }
    [NSUserDefaults.standardUserDefaults removeObjectForKey:LEFT_SOURCE];
    requested_source = selected_source = nil;
    previous_source = nil;
}
