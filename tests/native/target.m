// Feed made-up front applications and links to the same code the palette calls.
#include "../../native/mac/bloodcast_mac.m"

bool bloodcast_flow_done(void) { return false; }
@interface TestApp : NSObject
@property pid_t processIdentifier;
@property NSString *localizedName;
@property NSString *bundleIdentifier;
@property BOOL terminated;
- (BOOL)isTerminated;
@end
@implementation TestApp
- (BOOL)isTerminated { return self.terminated; }
@end

static TestApp *front;
static id current(id self, SEL cmd) { return front; }

int main(void) {
    @autoreleasepool {
        method_setImplementation(class_getInstanceMethod(NSWorkspace.class, @selector(frontmostApplication)), (IMP)current);
        uint8_t bytes[128];
        TestApp *editor = [TestApp new];
        editor.processIdentifier = getpid() + 1;
        editor.localizedName = @"Editor";
        front = editor;
        follow_front_app(NSWorkspace.sharedWorkspace);
        bloodcast_front_app(1, bytes, sizeof bytes);
        if (bloodcast_target() != editor.processIdentifier) return 1;
        front = [TestApp new];
        front.processIdentifier = getpid();
        g_wanted = @"bloodcast://clipboard";
        bloodcast_wanted(bytes, sizeof bytes);
        if (bloodcast_front_app(1, bytes, sizeof bytes) != 6 || bloodcast_target() != editor.processIdentifier) {
            puts("FAIL: link lost the editor");
            return 1;
        }
        editor.terminated = YES;
        g_wanted = @"bloodcast://emoji";
        bloodcast_wanted(bytes, sizeof bytes);
        bloodcast_front_app(1, bytes, sizeof bytes);
        if (bloodcast_target()) return 1;
        puts("ok  a link keeps the other app while it is running");
    }
}
