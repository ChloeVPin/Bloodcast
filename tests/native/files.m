// Checks which files are nobody's, and so stay out of Files, and what is found and comes first. For that it makes files in a new
// folder in the home folder, since Spotlight looks at no other, and deletes that folder again.
// Two of these can run at once.
#define LIST_ENDING [NSString stringWithFormat:@".checked%d", getpid()]
#include "../../native/mac/files_mac.m"
#include <libproc.h>
#include <mach-o/dyld.h>

static int g_bad;
static bool g_woken;

// What the app has elsewhere.
void bloodcast_wake_loop(void) { g_woken = true; }
NSString *bloodcast_text_of(const uint8_t *b, size_t n) { return [[NSString alloc] initWithBytes:b length:n encoding:NSUTF8StringEncoding]; }
NSString *bloodcast_shown_name(NSString *path) { return [@"Shown " stringByAppendingString:path.lastPathComponent]; }
uint64_t bloodcast_put_text(NSString *text, uint8_t *out, size_t cap) {
    NSData *d = [text dataUsingEncoding:NSUTF8StringEncoding];
    if (d.length > cap) return 0;
    memcpy(out, d.bytes, d.length);
    return d.length;
}

const char *bloodcast_self_path(void) {
    static char path[PATH_MAX];
    uint32_t room = sizeof path;
    return _NSGetExecutablePath(path, &room) ? NULL : path;
}

static void make(NSString *folder, NSString *name, int days) {
    NSString *path = [folder stringByAppendingPathComponent:name];
    NSFileManager *files = NSFileManager.defaultManager;
    [files createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    if ([name hasSuffix:@"/"]) [files createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    else [([name hasSuffix:@".plist"] ? [NSString stringWithFormat:@"<plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>%@</string></dict></plist>", @(days)] : @"one") writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil];
    if (days) [files setAttributes:@{ NSFileModificationDate: [NSDate dateWithTimeIntervalSinceNow:-86400.0 * days] } ofItemAtPath:path error:nil];
}

// The list that is asked instead of Spotlight, if any.
static List *g_own;

// The names of what is found in `folder`, with bars between them.
static NSString *found_in(NSString *folder, NSString *query, char kind) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *line in g_own ? find_listed(g_own, query, kind, @"home", kListed) : find_files(query, kind, @"home", kListed)) if ([line hasPrefix:[folder stringByAppendingString:@"/"]]) [names addObject:[[line componentsSeparatedByString:@"\t"][0] lastPathComponent]];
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

// Lists `folder` as if it were a home folder, with nothing in it that macOS asks about.
static void list_again(List *l, NSString *folder) {
    List now = {};
    g_list_top = folder.fileSystemRepresentation;
    list_files(&now, true, l, ^{});
    drop_list(l);
    *l = now;
}

static NSString *read_since(List *l, NSString *folder) {
    uint64_t before = g_list_read;
    list_again(l, folder);
    return @(g_list_read - before).stringValue;
}

// What only the own list has to get right: it takes over what is the same, sees what is not, and comes back whole from the disk.
static void check_list(NSString *folder) {
    List l = {};
    g_own = &l;
    list_again(&l, folder);
    expect(@"listing again", read_since(&l, folder), @"0");
    make(folder, @"Deep/er/zqdeep one.txt", 0);
    expect(@"folders read after two new ones", read_since(&l, folder), @"3");
    expect(@"a new file", found_in(folder, @"zqdeep", 0), @"zqdeep one.txt");
    [NSFileManager.defaultManager moveItemAtPath:[folder stringByAppendingPathComponent:@"Deep/er"] toPath:[folder stringByAppendingPathComponent:@"Deep/est"] error:nil];
    make(folder, @"Deep/est/Zqdeep two.txt", 9);
    expect(@"folders read after a new name", read_since(&l, folder), @"2");
    expect(@"files under a new name", found_in(folder, @"zqdeep", 0), @"zqdeep one.txt|Zqdeep two.txt");
    make(folder, @"Deep/est/Zqđến Tiếng Việt.txt", 0);
    make(folder, @"Deep/est/zqκαφές ёлка.txt", 0);
    make(folder, @"Deep/est/zq한국어 がっこう.txt", 0);
    make(folder, @"Deep/est/node_modules/zqnobody.txt", 0);
    make(folder, @"Deep/est/.zqhidden/zqnobody.txt", 0);
    list_again(&l, folder);
    expect(@"Vietnamese", found_in(folder, @"zqden tieng viet", 0), @"Zqđến Tiếng Việt.txt");
    expect(@"Greek and Russian", found_in(folder, @"zqκαφες елка", 0), @"zqκαφές ёлка.txt");
    expect(@"Korean and Japanese", found_in(folder, @"한국어 がっこう", 0), @"zq한국어 がっこう.txt");
    expect(@"what is nobody's", found_in(folder, @"zqnobody", 0), @"");
    save_list(&l, true);
    List back = saved_list(true);
    if (back.file_count != l.file_count || back.folder_count != l.folder_count || back.name_len != l.name_len || !back.name_len || memcmp(back.names, l.names, l.name_len) || memcmp(back.files, l.files, l.file_count * sizeof *l.files)) puts("FAIL  files: the list does not come back from the disk"), g_bad = 1;
    drop_list(&back);
    truncate(list_path(true).fileSystemRepresentation, 900);
    back = saved_list(true);
    if (back.folder_count) puts("FAIL  files: half a list is taken for one"), g_bad = 1;
    save_list(&l, true);
    int fd = open(list_path(true).fileSystemRepresentation, O_WRONLY);
    uint32_t wrong[64];
    memset(wrong, 0x7F, sizeof wrong);
    pwrite(fd, wrong, sizeof wrong, (off_t)(sizeof(ListHead) + l.name_len + 24));
    close(fd);
    back = saved_list(true);
    if (back.folder_count) puts("FAIL  files: a broken list is taken for one"), g_bad = 1;
    unlink(list_path(true).fileSystemRepresentation);
    [NSFileManager.defaultManager removeItemAtPath:[folder stringByAppendingPathComponent:@"Deep"] error:nil];
    list_again(&l, folder);
    expect(@"what is gone", found_in(folder, @"zqdeep", 0), @"");
    drop_list(&l);
    g_own = NULL;
}

// The answer to `query` as the app gets it, once it names `wanted`, or the last one.
static NSString *answer_as(NSString *how, NSString *query, NSString *wanted) {
    NSString *asked = [NSString stringWithFormat:@"%@\nmac\n0o\n%@", how, query], *last = @"none";
    bloodcast_look_for((const uint8_t *)asked.UTF8String, strlen(asked.UTF8String));
    for (int i = 0; i < 200; i++) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        NSMutableData *told = [NSMutableData dataWithLength:bloodcast_found(NULL, 0)];
        if (!told.length) continue;
        uint64_t n = bloodcast_found(told.mutableBytes, told.length);
        NSArray<NSString *> *lines = [[[NSString alloc] initWithBytes:told.bytes length:n encoding:NSUTF8StringEncoding] componentsSeparatedByString:@"\n"];
        expect(@"what was asked for", lines[0], [asked stringByReplacingOccurrencesOfString:@"\n" withString:@"\t"]);
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSUInteger k = 1; k < lines.count; k++) [names addObject:[[lines[k] componentsSeparatedByString:@"\t"][0] lastPathComponent]];
        last = [names componentsJoinedByString:@"|"];
        if ([last isEqual:wanted]) break;
    }
    return last;
}

static NSString *answer_to(NSString *query, NSString *wanted) { return answer_as(@"few\n-", query, wanted); }

static void wait_for_list(void) { for (int i = 0; i < 200 && g_list_making; i++) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]]; }

static void let_list_age(void) { dispatch_sync(search_queue(false), ^{ g_list_made = 0; }); }

// From what is typed to the answer, with the list made on the way.
static void check_answers(NSString *folder) {
    g_list_top = folder.fileSystemRepresentation;
    expect(@"the first answer", answer_to(@"zqv dots", @"Zqv-Dots.dwg|zqv other dots here.txt"), @"Zqv-Dots.dwg|zqv other dots here.txt");
    wait_for_list();
    make(folder, @"zqnew one.txt", 0);
    // Within ten seconds a list is taken for what is there.
    let_list_age();
    expect(@"a file that came since", answer_to(@"zqnew", @"zqnew one.txt"), @"zqnew one.txt");
    wait_for_list();
    [NSFileManager.defaultManager removeItemAtPath:[folder stringByAppendingPathComponent:@"zqnew one.txt"] error:nil];
    expect(@"a file that is gone, still in the list", answer_to(@"zqnew", @""), @"");
    if (access(list_path(true).fileSystemRepresentation, F_OK)) puts("FAIL  files: the first list is not kept"), g_bad = 1;
    bloodcast_own_list(0);
    dispatch_sync(search_queue(false), ^{});
    if (!access(list_path(true).fileSystemRepresentation, F_OK) || g_list.folder_count) puts("FAIL  files: the list is not forgotten"), g_bad = 1;
}

static bool ran(NSString *program, NSArray<NSString *> *arguments, NSString *folder) {
    NSTask *t = [NSTask new];
    t.executableURL = [NSURL fileURLWithPath:program];
    t.arguments = arguments;
    t.currentDirectoryURL = [NSURL fileURLWithPath:folder];
    t.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    if (![t launchAndReturnError:nil]) return false;
    [t waitUntilExit];
    return t.terminationStatus == 0;
}

static void write_to(NSString *folder, NSString *name, NSString *text, int days) {
    make(folder, name, 0);
    [text writeToFile:[folder stringByAppendingPathComponent:name] atomically:NO encoding:NSUTF8StringEncoding error:nil];
    [NSFileManager.defaultManager setAttributes:@{ NSFileModificationDate: [NSDate dateWithTimeIntervalSinceNow:-86400.0 * days] } ofItemAtPath:[folder stringByAppendingPathComponent:name] error:nil];
}

static void draw_pdf(NSString *path, NSArray<NSString *> *pages) {
    CGRect page = CGRectMake(0, 0, 600, 400);
    CGContextRef c = CGPDFContextCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], &page, NULL);
    for (NSString *text in pages) {
        CGPDFContextBeginPage(c, NULL);
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:c flipped:NO]];
        [text drawInRect:CGRectMake(40, 40, 520, 320) withAttributes:@{ NSFontAttributeName: [NSFont fontWithName:@"Helvetica" size:14] }];
        CGPDFContextEndPage(c);
    }
    [NSGraphicsContext setCurrentContext:nil];
    CGPDFContextClose(c);
    CGContextRelease(c);
}

static NSUInteger documents_kept(void) {
    KeptTexts k = open_texts(documents_path().fileSystemRepresentation);
    NSUInteger n = k.count;
    close_texts(&k);
    return n;
}

static int open_fds(void) { int n = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, NULL, 0); return n > 0 ? n / (int)sizeof(struct proc_fdinfo) : -1; }

static void check_handles(NSString *folder) {
    NSString *docx = [folder stringByAppendingPathComponent:@"word.docx"];
    const DocumentKind *kind = document_kind(docx.UTF8String);
    if (!kind) return;
    int before = open_fds();
    for (int i = 0; i < 200; i++) @autoreleasepool { (void)text_of_parts(docx, kind); }
    usleep(50000);
    if (open_fds() > before + 4) puts("FAIL  files: the parts of a document keep file descriptors"), g_bad = 1;
    before = open_fds();
    for (int i = 0; i < 30; i++) @autoreleasepool {
        Helper h = new_helper();
        if (h.task) { char *text = ask_helper(&h, docx, 0); free(text); }
        end_helper(&h);
    }
    usleep(50000);
    if (open_fds() > before + 4) puts("FAIL  files: a document reader keeps file descriptors"), g_bad = 1;
}

static void check_inside(NSString *folder) {
    NSString *in = [folder stringByAppendingPathComponent:@"Inside [1]"], *(^says_it)(NSString *, NSString *) = ^(NSString *query, NSString *wanted) { return answer_as(@"files\nw", query, wanted); };
    write_to(in, @"plain.txt", @"The zqwalrus said “zqquoted” things, and 今日は猫を見た.", 1);
    write_to(in, @"other.md", @"Nothing of it: xzqwalrus.", 2);
    write_to(in, @"source.txt", @"A zqwalrus and the café.\nZqsecond line", 0);
    for (NSString *type in @[@"docx", @"odt", @"rtf", @"doc"]) if (!ran(@"/usr/bin/textutil", @[@"-convert", type, @"source.txt", @"-output", [@"word." stringByAppendingString:type]], in)) puts("      files: textutil makes no documents here");
    [NSFileManager.defaultManager removeItemAtPath:[in stringByAppendingPathComponent:@"source.txt"] error:nil];
    write_to(in, @"xl/sharedStrings.xml", @"<sst><si><r><t>zqwal</t></r><r><t>rus</t></r></si><si><t>R&amp;D &#x7A;qcell</t></si></sst>", 0);
    write_to(in, @"ppt/slides/slide1.xml", @"<p:sld><a:p><a:r><a:t>zqwalrus</a:t></a:r></a:p><a:p><a:r><a:t>zqslide</a:t></a:r></a:p></p:sld>", 0);
    write_to(in, @"OEBPS/one.xhtml", @"<html><style>zqstyle</style><p>zqwalrus</p><p>zqbook</p></html>", 0);
    ran(@"/usr/bin/zip", @[@"-qrm", @"sheet.xlsx", @"xl"], in), ran(@"/usr/bin/zip", @[@"-qrm", @"slides.pptx", @"ppt"], in), ran(@"/usr/bin/zip", @[@"-qrm", @"book.epub", @"OEBPS"], in);
    draw_pdf([in stringByAppendingPathComponent:@"paper.pdf"], @[@"First page", @"A zqwalrus in the zqoffice, and an exam-\nple of zqfinancial offers"]);
    write_to(in, @"broken.pdf", @"%PDF-1.7 zqwalrus", 0);
    NSArray<NSString *> *all = @[@"word.docx", @"word.odt", @"word.rtf", @"word.doc", @"sheet.xlsx", @"slides.pptx", @"book.epub", @"paper.pdf"];
    for (NSUInteger i = 0; i < all.count; i++) [NSFileManager.defaultManager setAttributes:@{ NSFileModificationDate: [NSDate dateWithTimeIntervalSinceNow:-3600.0 * (i + 1)] } ofItemAtPath:[in stringByAppendingPathComponent:all[i]] error:nil];
    let_list_age();
    NSString *wanted = [[all componentsJoinedByString:@"|"] stringByAppendingString:@"|plain.txt"];
    expect(@"a word in every kind of document", says_it(@"zqwalrus", wanted), wanted);
    check_handles(in);
    // With the broken one, and the sheet that is there already.
    expect(@"documents that are kept", @(documents_kept()).stringValue, @"10");
    struct { NSString *query, *names; } asked[] = {
        { @"ZQWALRUS cafe", @"word.docx|word.odt|word.rtf|word.doc" }, { @"zqsecond line", @"word.docx|word.odt|word.rtf|word.doc" }, { @"zqcell r&d", @"sheet.xlsx" }, { @"zqslide", @"slides.pptx" }, { @"zqbook", @"book.epub" }, { @"zqstyle", @"" },
        { @"zqoffice", @"paper.pdf" }, { @"zqfinancial example", @"paper.pdf" }, { @"zqquoted", @"plain.txt" }, { @"猫", @"plain.txt" }, { @"zqnowhere", @"" },
    };
    for (size_t i = 0; i < sizeof asked / sizeof *asked; i++) expect([@"inside files, asked for " stringByAppendingString:asked[i].query], says_it(asked[i].query, asked[i].names), asked[i].names);
    struct stat kept;
    if (stat(documents_path().fileSystemRepresentation, &kept) || (kept.st_mode & 0777) != 0600) puts("FAIL  files: others can read what documents say"), g_bad = 1;
    [NSFileManager.defaultManager removeItemAtPath:[in stringByAppendingPathComponent:@"paper.pdf"] error:nil];
    ran(@"/usr/bin/zip", @[@"-qd", @"slides.pptx", @"ppt/slides/slide1.xml"], in);
    let_list_age();
    expect(@"a document that is gone", says_it(@"zqoffice", @""), @"");
    expect(@"a document that changed", says_it(@"zqslide", @""), @"");
    if ([[NSData dataWithContentsOfFile:documents_path()] rangeOfData:[NSData dataWithBytes:"zqoffice" length:8] options:0 range:NSMakeRange(0, (NSUInteger)[NSFileManager.defaultManager attributesOfItemAtPath:documents_path() error:nil].fileSize)].length) puts("FAIL  files: what a document said is kept without it"), g_bad = 1;
    truncate(documents_path().fileSystemRepresentation, 40);
    expect(@"documents after the kept file broke", says_it(@"zqbook", @"book.epub"), @"book.epub");
    bloodcast_own_list(0);
    dispatch_sync(search_queue(false), ^{});
    if (!access(documents_path().fileSystemRepresentation, F_OK)) puts("FAIL  files: what documents say is not forgotten"), g_bad = 1;
    [NSFileManager.defaultManager removeItemAtPath:in error:nil];
}

static void check_going(void) {
    NSString *home = [NSHomeDirectory() stringByAppendingString:@"/"];
    struct { NSString *folder; const char *name; bool mounted; Going goes; } all[] = {
        { home, "Documents", false, GOES_IN_LATER }, { home, "Code", false, GOES_IN }, { home, "Pictures", false, GOES_IN }, { [home stringByAppendingString:@"Code/"], "Documents", false, GOES_IN },
        { [home stringByAppendingString:@"Library/"], "CloudStorage", false, GOES_IN_LATER }, { [home stringByAppendingString:@"Library/"], "Mail", false, STAYS_OUT }, { [home stringByAppendingString:@"Code/Library/"], "Mail", false, GOES_IN },
        { [home stringByAppendingString:@"Music/"], "Music", false, STAYS_OUT }, { [home stringByAppendingString:@"Movies/"], "TV", false, STAYS_OUT }, { [home stringByAppendingString:@"Music/"], "Mine", false, GOES_IN },
        { @"/", "System", false, STAYS_OUT }, { @"/", "Volumes", false, GOES_IN_LATER }, { @"/", "Users", false, GOES_IN }, { @"/Users/other/Library/", "Mail", false, STAYS_OUT }, { [home stringByAppendingString:@"Code/"], "node_modules", false, STAYS_OUT },
        { [home stringByAppendingString:@"Code/"], "Server", true, STAYS_OUT }, { @"/Volumes/", "Server that is not there", true, STAYS_OUT },
    };
    g_list_top = "/";
    for (size_t i = 0; i < sizeof all / sizeof *all; i++) expect([NSString stringWithFormat:@"going from %@ into %s", all[i].folder, all[i].name], @(going_into(all[i].folder.fileSystemRepresentation, all[i].name, all[i].mounted)).stringValue, @(all[i].goes).stringValue);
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
    struct { NSString *query; char kind; NSString *names; } asked[] = {
        { @"zqv dots", 0, @"Zqv-Dots.dwg|zqv other dots here.txt" }, { @"dots zqv", 0, @"Zqv-Dots.dwg|zqv other dots here.txt" }, { @"zqw budget v2", 0, @"Zqw_Budget.v2.xlsx|zqw about the budget.v2 meeting.txt" }, { @"zqu dots", 0, @"zqu dots.txt|Zqu_Dots.txt" },
        { @"zqx 100%", 0, @"zqx 100% done.txt" }, { @"zqx c++", 0, @"zqx C++ notes.txt" }, { @"zqx f#", 0, @"zqx F# (new).txt" }, { @"zqx (new)", 0, @"zqx F# (new).txt" }, { @"zqx o'brien", 0, @"zqx O'Brien.txt" }, { @"zqx o'brennan", 0, @"zqx O’Brennan.txt" }, { @"zqx o’brien", 0, @"zqx O'Brien.txt" }, { @"zqx l'été", 0, @"zqx L'été.txt" },
        { @"zqlodzka", 0, @"zqt Zqłódźka.txt|xzqłódźkay.txt" }, { @"zqorsted", 0, @"zqt Zqørsted.txt|xxzqorstedyy.txt" }, { @"zqstrasse", 0, @"zqt Zqstraße.txt" },
        { @"folder zqs taxes", 0, @"zqs taxes" }, { @"zqs taxes folder", 0, @"zqs taxes" }, { @"zqs taxes", 'd', @"zqs taxes" }, { @"zqr new folder", 0, @"zqr new folder|zqr new folder.txt" },
        { @"zqkind", 'v', @"zqkind.mkv" }, { @"zqkind", 'z', @"zqkind.rar" }, { @"zqkind .ts", 't', @"zqkind.ts" }, { @"zqkind .tex", 't', @"zqkind.tex" }, { @"zqapp", 0, @"" },
    };
    List own = {};
    list_again(&own, folder);
    g_own = &own;
    for (size_t i = 0; i < sizeof asked / sizeof *asked; i++) expect([@"the own list, asked for " stringByAppendingString:asked[i].query], found_in(folder, asked[i].query, asked[i].kind), asked[i].names);
    g_own = NULL;
    drop_list(&own);
    check_list(folder);
    check_answers(folder);
    check_inside(folder);
    if (!waits_for(folder, @"zqlast", @"zqlast.txt") || !waits_for(folder, @"zqkind png", @"zqkind.png")) { puts("      files: Spotlight does not look at new files here, so what it finds is not checked"); return; }
    for (size_t i = 0; i < sizeof asked / sizeof *asked; i++) expect(asked[i].query, found_in(folder, asked[i].query, asked[i].kind), asked[i].names);
    NSMutableArray<NSString *> *apps = [NSMutableArray array];
    // Spotlight takes a while for an app on a busy Mac.
    for (int i = 0; i < 40 && apps.count < 2; i++) {
        if (i) usleep(250000);
        [apps removeAllObjects];
        for (NSString *path in find_apps()) if ([path hasPrefix:folder]) [apps addObject:path.lastPathComponent];
    }
    expect(@"looking for apps", [[apps sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@"|"], @"Zqapp.app|Zqother.app");
    g_woken = false;
    bloodcast_look_for_apps();
    for (int i = 0; i < 100 && !g_woken; i++) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    NSMutableData *told = [NSMutableData dataWithLength:bloodcast_apps_found(NULL, 0)];
    uint64_t n = bloodcast_apps_found(told.mutableBytes, told.length);
    NSString *lines = [[NSString alloc] initWithBytes:told.bytes length:n encoding:NSUTF8StringEncoding];
    if (![lines containsString:[NSString stringWithFormat:@"\n%@/Zqother.app\tShown Zqother\n", folder]] || bloodcast_apps_found(NULL, 0)) puts("FAIL  files: the list of apps is not handed over once"), g_bad = 1;
}

int main(void) {
    if (bloodcast_reader()) return 0;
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
        check_going();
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
