// Checks that reading a copy never holds up the main thread: neither a large picture, nor an app that promised what it copied and hangs.
// The clipboard is one of its own.
#import "../../native/mac/shared.h"
#include <objc/runtime.h>
#include <signal.h>
#include <spawn.h>
#include "stand_ins.inc"

uint64_t bloodcast_clipboard_ready(int64_t stamp, uint64_t most);
int64_t bloodcast_clipboard_files(int64_t stamp, uint8_t *out, size_t cap);
int64_t bloodcast_clipboard_text(int64_t stamp, uint8_t *out, size_t cap);
int64_t bloodcast_clipboard_picture(int64_t stamp, uint8_t *out, size_t cap);

static NSPasteboard *g_board;
static NSData *g_kept;
static bool g_secret;
static NSPasteboard *made_up(id self, SEL name) { (void)self, (void)name; return g_board; }
int64_t bloodcast_clipboard_stamp(void) { return (g_board.changeCount + 1) * (g_secret ? -1 : 1); }
int64_t bloodcast_lent_stamp(void) { return 0; }
void bloodcast_keep_picture(uint64_t name, NSData *png) { (void)name; g_kept = png; }

@interface Promise : NSObject <NSPasteboardItemDataProvider>
@end
@implementation Promise
- (void)pasteboard:(NSPasteboard *)pb item:(NSPasteboardItem *)item provideDataForType:(NSPasteboardType)type { (void)pb; [item setString:@"late" forType:type]; }
@end

// Another process: it promises a text on the clipboard `name`, and hangs.
static int promise(const char *name) {
    static Promise *p;
    p = [Promise new];
    NSPasteboard *pb = [NSPasteboard pasteboardWithName:@(name)];
    NSPasteboardItem *item = [NSPasteboardItem new];
    [item setDataProvider:p forTypes:@[NSPasteboardTypeString]];
    [pb clearContents];
    [pb writeObjects:@[item]];
    sleep(20);
    return 0;
}

static double g_held;
// How `ready` answers, once it says something else than 0, with the main thread going on. Keeps the longest time in which it stood still.
static uint64_t ready(uint64_t most) {
    double start = CFAbsoluteTimeGetCurrent(), before = start;
    g_held = 0;
    for (;;) {
        uint64_t said = bloodcast_clipboard_ready(bloodcast_clipboard_stamp(), most);
        double now = CFAbsoluteTimeGetCurrent();
        g_held = MAX(g_held, now - before);
        before = now;
        if (said || now - start > 5) return said;
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.005, true);
    }
}
static NSString *took(int64_t (*from)(int64_t, uint8_t *, size_t)) {
    uint8_t out[4096];
    int64_t n = from(bloodcast_clipboard_stamp(), out, sizeof out);
    return n < 0 ? @"-1" : bloodcast_text_of(out, (size_t)n);
}
static pid_t g_child;
static void end(int code) {
    if (g_child) kill(g_child, SIGKILL);
    [g_board releaseGlobally];
    exit(code);
}
static void expect(const char *what, bool ok) {
    if (ok) return;
    fprintf(stderr, "clipboard: FAILED %s (stood still for %.0f ms)\n", what, g_held * 1e3);
    end(1);
}
static void copy(NSString *text) {
    [g_board clearContents];
    [g_board setString:text forType:NSPasteboardTypeString];
}

int main(int count, char **args) {
    @autoreleasepool {
        if (count > 1) return promise(args[1]);
        g_board = [NSPasteboard pasteboardWithUniqueName];
        class_replaceMethod(object_getClass(NSPasteboard.class), @selector(generalPasteboard), (IMP)made_up, "@@:");

        copy(@"one");
        expect("a text is read", ready(1000) == 1 && [took(bloodcast_clipboard_files) isEqual:@""] && [took(bloodcast_clipboard_text) isEqual:@"one"]);
        expect("a text is handed over once", [took(bloodcast_clipboard_text) isEqual:@"-1"]);
        ready(0);
        copy(@"two");
        expect("another copy is not taken for the one before", [took(bloodcast_clipboard_text) isEqual:@"-1"] && ready(0) == 1 && [took(bloodcast_clipboard_text) isEqual:@"two"]);
        copy(@"secret");
        ready(0);
        g_secret = true;
        expect("what is marked as a secret late is not told", ready(0) == 1 && [took(bloodcast_clipboard_text) isEqual:@"-1"]);
        g_secret = false;

        int w = 2400, h = 1500;
        NSBitmapImageRep *made = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:w pixelsHigh:h bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:w * 4 bitsPerPixel:32];
        for (int i = 0; i < w * h * 4; i++) made.bitmapData[i] = i % 4 == 3 ? 255 : (uint8_t)(i / 97 + (i >> 13));
        [g_board clearContents];
        [g_board setData:made.TIFFRepresentation forType:NSPasteboardTypeTIFF];
        expect("a picture that nobody wants is not read", ready(0) == 1 && [took(bloodcast_clipboard_picture) isEqual:@""] && !g_kept);
        expect("a picture becomes a PNG beside the main thread", ready(1 << 30) == 1 && g_held < 0.03 && [took(bloodcast_clipboard_picture) containsString:@"\t2400\t1500\t"] && g_kept.length);

        // The child has the name of the clipboard as its argument, and nothing on it is private.
        NSInteger before = g_board.changeCount;
        extern char **environ;
        posix_spawn(&g_child, args[0], NULL, NULL, (char *[]){args[0], (char *)g_board.name.UTF8String, NULL}, environ);
        for (int i = 0; i < 400 && ![g_board availableTypeFromArray:@[NSPasteboardTypeString]]; i++) usleep(10000);
        expect("another app copies", g_board.changeCount != before);
        expect("one that hangs keeps nobody waiting", ready(0) == 2 && g_held < 0.05 && [took(bloodcast_clipboard_text) isEqual:@"-1"]);
        copy(@"three");
        expect("nor does it hold up the next copy", ready(0) == 1 && g_held < 0.05 && [took(bloodcast_clipboard_text) isEqual:@"three"]);
    }
    puts("clipboard ok");
    end(0);
}
