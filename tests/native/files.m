// Checks which files native/mac/files_mac.m leaves out of a search. It looks for nothing, and only reads paths.
#include "../../native/mac/files_mac.m"

static int g_failed;
static void check(NSString *path, bool clutter) {
    bool ok = is_clutter(path) == clutter;
    printf("%s  %s %s\n", ok ? "ok  " : "FAIL", path.UTF8String, clutter ? "is left out" : "is found");
    g_failed += !ok;
}

int main(void) {
    @autoreleasepool {
        NSString *home = NSHomeDirectory();
        for (NSString *p in @[@"Library/Caches/a.txt", @"Library/Application Support/Some App/a.txt", @"Code/node_modules/a.js", @"Code/.git/config", @"Applications/A.app/Contents/Info.plist"]) check([home stringByAppendingPathComponent:p], true);
        for (NSString *p in @[@"/System/Volumes/Data/Users/someone/Library/Caches/a.txt", @"/Library/Fonts/a.ttf", @"/System/Library/a.txt", @"/Users/someone/Library/Caches/a.txt"]) check(p, true);
        for (NSString *p in @[@"Documents/Library/a.pdf", @"Documents/Work/Library/Books/a.pdf", @"Library/Mobile Documents/com~apple~CloudDocs/a.pdf", @"Library/Mobile Documents/com~apple~CloudDocs/Library/a.pdf", @"Library/CloudStorage/Some Drive/a.pdf"]) check([home stringByAppendingPathComponent:p], false);
        for (NSString *p in @[@"/System/Volumes/Data/Users/someone/Documents/Library/a.pdf", @"/Volumes/Disk/Library/a.pdf", @"/Users/someone/Documents/Library/a.pdf"]) check(p, false);
    }
    return g_failed != 0;
}
