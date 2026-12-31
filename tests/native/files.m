// Checks which files are nobody's, and so stay out of Files, and what is found and comes first. For that it makes files in a new
// folder in the home folder, since Spotlight looks at no other, and deletes that folder again.
#include "../../native/mac/files_mac.m"

static int g_bad;
static bool g_woken;

// What the app has elsewhere.
void bloodcast_wake_loop(void) { g_woken = true; }
NSString *bloodcast_shown_name(NSString *path) { return [@"Shown " stringByAppendingString:path.lastPathComponent]; }
uint64_t bloodcast_put_text(NSString *text, uint8_t *out, size_t cap) {
    NSData *d = [text dataUsingEncoding:NSUTF8StringEncoding];
    if (d.length > cap) return 0;
    memcpy(out, d.bytes, d.length);
    return d.length;
}

static void make(NSString *folder, NSString *name, int days) {
    NSString *path = [folder stringByAppendingPathComponent:name];
    NSFileManager *files = NSFileManager.defaultManager;
    [files createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    if ([name hasSuffix:@"/"]) [files createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    else [([name hasSuffix:@".plist"] ? [NSString stringWithFormat:@"<plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>%@</string></dict></plist>", @(days)] : @"one") writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil];
    if (days) [files setAttributes:@{ NSFileModificationDate: [NSDate dateWithTimeIntervalSinceNow:-86400.0 * days] } ofItemAtPath:path error:nil];
}

// The names of what is found in `folder`, with bars between them.
static NSString *found_in(NSString *folder, NSString *query, char kind) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *line in find_files(query, kind, @"home", kListed)) if ([line hasPrefix:[folder stringByAppendingString:@"/"]]) [names addObject:[[line componentsSeparatedByString:@"\t"][0] lastPathComponent]];
    // The disk may keep the marks apart from their letters.
    return [names componentsJoinedByString:@"|"].precomposedStringWithCanonicalMapping;
}

static void expect(NSString *what, NSString *is, NSString *wanted) {
    if (![is isEqual:wanted]) printf("FAIL  files: %s gives %s and not %s\n", what.UTF8String, is.UTF8String, wanted.UTF8String), g_bad = 1;
}

static bool waits_for(NSString *folder, NSString *query, NSString *name) {
    for (int i = 0; i < 60; i++, usleep(250000)) if ([found_in(folder, query, 0) isEqual:name]) return true;
    return false;
}

static void check_kinds(void) {
    struct { NSString *name, *type; long long size; char kind; } all[] = {
        { @"a.ts", @"public.movie", 900, 't' }, { @"a.MTS", @"public.movie", 900, 't' }, { @"a.mts", @"public.movie", 90000000, 'v' }, { @"a.mp4", @"public.movie", 900, 'v' },
        { @"a.mkv", @"dyn.a", 900, 'v' }, { @"a.RAR", @"dyn.a", 900, 'z' }, { @"a.zst", @"dyn.a", 900, 'z' }, { @"a.tex", @"dyn.a", 900, 't' }, { @"a.opus", @"dyn.a", 900, 'a' }, { @"a.dwg", @"dyn.a", 900, 'o' },
        { @"a.mkv", @"public.folder", 0, 'd' }, { @"rar", @"dyn.a", 900, 'o' },
    };
    for (size_t i = 0; i < sizeof all / sizeof *all; i++) expect(all[i].name, [NSString stringWithFormat:@"%c", kind_of(@[all[i].type], all[i].name, all[i].size)], [NSString stringWithFormat:@"%c", all[i].kind]);
}

static void check_found(NSString *folder) {
    struct { NSString *name; int days; } files[] = {
        { @"Zqv-Dots.dwg", 400 }, { @"zqv other dots here.txt", 0 }, { @"Zqw_Budget.v2.xlsx", 300 }, { @"zqw about the budget.v2 meeting.txt", 0 }, { @"zqu dots.txt", 500 }, { @"Zqu_Dots.txt", 0 },
        { @"zqx 100% done.txt", 0 }, { @"zqx C++ notes.txt", 0 }, { @"zqx F# (new).txt", 0 }, { @"zqx O'Brien.txt", 0 }, { @"zqx O’Brennan.txt", 0 }, { @"zqx L'été.txt", 0 },
        { @"xzqłódźkay.txt", 900 }, { @"zqt Zqłódźka.txt", 0 }, { @"xxzqorstedyy.txt", 900 }, { @"zqt Zqørsted.txt", 0 }, { @"zqt Zqstraße.txt", 0 },
        { @"zqs taxes/", 0 }, { @"zqs taxes.txt", 0 }, { @"zqr new folder/", 0 }, { @"zqr new folder.txt", 9 },
        { @"zqkind.ts", 0 }, { @"zqkind.mkv", 0 }, { @"zqkind.rar", 0 }, { @"zqkind.tex", 0 }, { @"zqkind.png", 0 },
        // The number is what the app calls itself.
        { @"One/Zqapp.app/Contents/Info.plist", 1 }, { @"Two/Zqapp.app/Contents/Info.plist", 1 }, { @"Zqother.app/Contents/Info.plist", 2 }, { @"Zqother.app/Contents/Zqpart.app/Contents/Info.plist", 3 },
        { @"Zq.xcarchive/Products/Applications/Zqkept.app/Contents/Info.plist", 4 }, { @"Zqphone.app/Info.plist", 5 }, { @".Trash/Zqgone.app/Contents/Info.plist", 6 }, { @"zqlast.txt", 0 },
    };
    for (size_t i = 0; i < sizeof files / sizeof *files; i++) make(folder, files[i].name, files[i].days);
    if (!waits_for(folder, @"zqlast", @"zqlast.txt") || !waits_for(folder, @"zqkind png", @"zqkind.png")) { puts("      files: Spotlight does not look at new files here, so what it finds is not checked"); return; }
    struct { NSString *query; char kind; NSString *names; } asked[] = {
        { @"zqv dots", 0, @"Zqv-Dots.dwg|zqv other dots here.txt" }, { @"dots zqv", 0, @"Zqv-Dots.dwg|zqv other dots here.txt" }, { @"zqw budget v2", 0, @"Zqw_Budget.v2.xlsx|zqw about the budget.v2 meeting.txt" }, { @"zqu dots", 0, @"zqu dots.txt|Zqu_Dots.txt" },
        { @"zqx 100%", 0, @"zqx 100% done.txt" }, { @"zqx c++", 0, @"zqx C++ notes.txt" }, { @"zqx f#", 0, @"zqx F# (new).txt" }, { @"zqx (new)", 0, @"zqx F# (new).txt" }, { @"zqx o'brien", 0, @"zqx O'Brien.txt" }, { @"zqx o'brennan", 0, @"zqx O’Brennan.txt" }, { @"zqx o’brien", 0, @"zqx O'Brien.txt" }, { @"zqx l'été", 0, @"zqx L'été.txt" },
        { @"zqlodzka", 0, @"zqt Zqłódźka.txt|xzqłódźkay.txt" }, { @"zqorsted", 0, @"zqt Zqørsted.txt|xxzqorstedyy.txt" }, { @"zqstrasse", 0, @"zqt Zqstraße.txt" },
        { @"folder zqs taxes", 0, @"zqs taxes" }, { @"zqs taxes folder", 0, @"zqs taxes" }, { @"zqs taxes", 'd', @"zqs taxes" }, { @"zqr new folder", 0, @"zqr new folder|zqr new folder.txt" },
        { @"zqkind", 'v', @"zqkind.mkv" }, { @"zqkind", 'z', @"zqkind.rar" }, { @"zqkind .ts", 't', @"zqkind.ts" }, { @"zqkind .tex", 't', @"zqkind.tex" }, { @"zqapp", 0, @"" },
    };
    for (size_t i = 0; i < sizeof asked / sizeof *asked; i++) expect(asked[i].query, found_in(folder, asked[i].query, asked[i].kind), asked[i].names);
    NSMutableArray<NSString *> *apps = [NSMutableArray array];
    for (NSString *path in find_apps()) if ([path hasPrefix:folder]) [apps addObject:path.lastPathComponent];
    expect(@"looking for apps", [[apps sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@"|"], @"Zqapp.app|Zqother.app");
    bloodcast_look_for_apps();
    for (int i = 0; i < 100 && !g_woken; i++) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    NSMutableData *told = [NSMutableData dataWithLength:bloodcast_apps_found(NULL, 0)];
    uint64_t n = bloodcast_apps_found(told.mutableBytes, told.length);
    NSString *lines = [[NSString alloc] initWithBytes:told.bytes length:n encoding:NSUTF8StringEncoding];
    if (![lines containsString:[NSString stringWithFormat:@"\n%@/Zqother.app\tShown Zqother\n", folder]] || bloodcast_apps_found(NULL, 0)) puts("FAIL  files: the list of apps is not handed over once"), g_bad = 1;
}

int main(void) {
    @autoreleasepool {
        NSString *home = NSHomeDirectory();
        struct { NSString *path; bool clutter; } all[] = {
            // A folder that someone calls Library is theirs.
            { [home stringByAppendingString:@"/Documents/Library/Books/one.txt"], false }, { @"/Users/other/Documents/Library/one.txt", false }, { @"/Volumes/Disk/Library/one.txt", false },
            { [home stringByAppendingString:@"/Library"], false }, { @"/Users/Shared/one/Library/two.txt", false },
            { [home stringByAppendingString:@"/Library/Caches/one.txt"], true }, { @"/Users/other/Library/Mail/one.txt", true }, { @"/Library/Fonts/one.ttf", true }, { @"/System/Library/one.txt", true },
            { @"/System/Volumes/Data/Users/other/Library/Mail/one.txt", true }, { @"/System/Volumes/Data/Library/Fonts/one.ttf", true }, { @"/System/Volumes/Data/Users/other/Documents/Library/one.txt", false },
            { [home stringByAppendingString:@"/Library/Mobile Documents/com~apple~CloudDocs/one.txt"], false }, { [home stringByAppendingString:@"/Library/CloudStorage/Drive/one.txt"], false },
            { [home stringByAppendingString:@"/Code/node_modules/one.js"], true }, { [home stringByAppendingString:@"/.config/one"], true }, { @"/Applications/One.app/Contents/one", true },
        };
        for (size_t i = 0; i < sizeof all / sizeof *all; i++) if (is_clutter(all[i].path) != all[i].clutter) printf("FAIL  files: %s is %s\n", all[i].path.UTF8String, all[i].clutter ? "clutter" : "somebody's"), g_bad = 1;
        NSArray<NSString *> *places = @[@"home", @"/Users/one/Code", @"/Users/one/Old"];
        if (!is_left_out(@"/Users/one/Code/a/b.txt", places) || !is_left_out(@"/Users/one/Old", places) || !is_left_out(@"/System/Volumes/Data/Users/one/Code/b.txt", places) || is_left_out(@"/Users/one/Codes/a.txt", places) || is_left_out(@"/Users/one/Documents/Code/a.txt", places) || is_left_out(@"home/a.txt", places)) puts("FAIL  files: what is left out"), g_bad = 1;
        check_kinds();
        char made[1024];
        snprintf(made, sizeof made, "%s/bloodcast-check.XXXXXX", home.fileSystemRepresentation);
        if (mkdtemp(made)) {
            check_found(@(made));
            [NSFileManager.defaultManager removeItemAtPath:@(made) error:nil];
        }
        if (!g_bad) puts("ok    files");
        return g_bad;
    }
}
