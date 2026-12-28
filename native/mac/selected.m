// The text that is selected in the app the palette was opened over, read through Accessibility.
#import "shared.h"
#import <ApplicationServices/ApplicationServices.h>
#include <unistd.h>

int64_t bloodcast_target(void);
uint64_t bloodcast_can_paste(void);

static id fact(AXUIElementRef of, CFStringRef name) {
    CFTypeRef value = NULL;
    return AXUIElementCopyAttributeValue(of, name, &value) == kAXErrorSuccess ? CFBridgingRelease(value) : nil;
}

// What is selected where the cursor is, `""` when nothing is, or nil when the app doesn't say.
static NSString *selected_in(AXUIElementRef app) {
    id focus = fact(app, kAXFocusedUIElementAttribute);
    if (!focus) return nil;
    AXUIElementRef element = (__bridge AXUIElementRef)focus;
    // Each element has a limit of its own.
    AXUIElementSetMessagingTimeout(element, 0.25);
    if ([fact(element, kAXSubroleAttribute) isEqual:(__bridge id)kAXSecureTextFieldSubrole]) return @"";
    id text = fact(element, kAXSelectedTextAttribute);
    if ([text isKindOfClass:NSString.class] && [text length]) return text;
    // Web pages know their selection as a range of marks.
    id range = fact(element, CFSTR("AXSelectedTextMarkerRange"));
    CFTypeRef value = NULL;
    if (range && AXUIElementCopyParameterizedAttributeValue(element, CFSTR("AXStringForTextMarkerRange"), (__bridge CFTypeRef)range, &value) == kAXErrorSuccess) text = CFBridgingRelease(value);
    return [text isKindOfClass:NSString.class] ? text : nil;
}

// For how long an app may keep the palette waiting, in seconds.
static const CFTimeInterval kPatience = 0.8;

// Copies the selected text. Returns its byte count, 0 when there is none, -1 when macOS wants the user's permission
// first, or -2 when it is longer than `cap`.
int64_t bloodcast_selected_text(uint8_t *out, size_t cap) {
    @autoreleasepool {
        if (bloodcast_target() <= 0) return 0;
        if (!bloodcast_can_paste()) return -1;
        AXUIElementRef app = AXUIElementCreateApplication((pid_t)bloodcast_target());
        AXUIElementSetMessagingTimeout(app, 0.25);
        CFAbsoluteTime until = CFAbsoluteTimeGetCurrent() + kPatience;
        NSString *text = selected_in(app);
        if (!text && CFAbsoluteTimeGetCurrent() < until - kPatience / 2) {
            // Apps built on Chromium describe their pages only once somebody asks for it, and need a moment.
            CFStringRef enhanced = CFSTR("AXEnhancedUserInterface");
            bool was = [fact(app, enhanced) isEqual:@YES];
            AXUIElementSetAttributeValue(app, CFSTR("AXManualAccessibility"), kCFBooleanTrue);
            if (!was) AXUIElementSetAttributeValue(app, enhanced, kCFBooleanTrue);
            while (!text.length && CFAbsoluteTimeGetCurrent() < until) {
                usleep(50000);
                text = selected_in(app);
            }
            // Left on, it makes windows move slowly. VoiceOver turns it on for itself.
            if (!was) AXUIElementSetAttributeValue(app, enhanced, kCFBooleanFalse);
        }
        CFRelease(app);
        NSUInteger len = [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (len > cap) return -2;
        if (len) memcpy(out, text.UTF8String, len);
        return (int64_t)len;
    }
}
