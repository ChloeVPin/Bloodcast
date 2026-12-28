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
    } else {
        for (id source in keyboard_sources()) {
            if ([source_id(source) isEqualToString:request]) { target = source; break; }
        }
    }
    if (!target) return;
    id current = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
    if (current && ![source_id(target) isEqualToString:source_id(current)] &&
        TISSelectInputSource((__bridge TISInputSourceRef)target) == noErr)
        selected_source = source_id(target);
}

void bloodcast_restore_input(void) {
    // Leave a manual change or another app's own source alone.
    if (selected_source && ![selected_source isEqualToString:source_id(previous_source)]) {
        id current = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
        if ([source_id(current) isEqualToString:selected_source])
            TISSelectInputSource((__bridge TISInputSourceRef)previous_source);
    }
    requested_source = selected_source = nil;
    previous_source = nil;
}
