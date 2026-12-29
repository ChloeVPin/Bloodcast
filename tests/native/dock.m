// Checks native/mac/dock.inc with tiles that are made up. The Dock of this Mac is left alone.
#include "../../native/mac/dock.inc"

static int g_failed;
static void check(bool ok, const char *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what);
    g_failed += !ok;
}
static NSDictionary *tile(NSString *url) { return @{ @"GUID": @(url.length), @"tile-type": @"file-tile", @"tile-data": @{ @"book": [NSData data], @"file-data": @{ @"_CFURLString": url, @"_CFURLStringType": @15 } } }; }

int main(void) {
    @autoreleasepool {
        NSArray *tiles = @[tile(@"file:///Applications/Visual%20Studio%20Code.app/"), @{ @"tile-type": @"spacer-tile", @"tile-data": @{} }, tile(@"/Applications/Old.app"), @"broken", tile(@"file:///System/Applications/Mail.app/")];
        check(dock_has(tiles, @"/Applications/Visual Studio Code.app") && dock_has(tiles, @"/Applications/Old.app") && !dock_has(tiles, @"/Applications/Code.app"), "an app in the Dock is known, however its place is written");
        NSArray *more = dock_with(tiles, @"/Applications/It's Ünique.app");
        check(more.count == 6 && [[more subarrayWithRange:NSMakeRange(0, 5)] isEqual:tiles] && dock_has(more, @"/Applications/It's Ünique.app"), "a new one comes last, and every other tile stays as it was");
        check([NSPropertyListSerialization propertyList:more isValidForFormat:NSPropertyListBinaryFormat_v1_0], "that can be written down");
        check([dock_with(more, @"/Applications/It's Ünique.app") isEqual:more], "none is there twice");
        check([dock_without(more, @"/Applications/It's Ünique.app") isEqual:tiles], "taken out again, the others are as before");
        check([dock_without(tiles, @"/Applications/None.app") isEqual:tiles] && dock_without(tiles, @"/Applications/Old.app").count == 4, "only the app that is meant goes");
    }
    return g_failed > 0;
}
