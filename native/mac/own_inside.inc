// The words inside files without Spotlight, for those in the own list. Plain texts that may have them are read while the user waits, the newest
// first. Documents are read once, by a second Bloodcast, and what they say is kept.
#include <sys/wait.h>

#pragma mark Reading a document, in the second Bloodcast

// A document that takes longer than this is given up.
#define DOCUMENT_SECONDS 20

@protocol PdfPage
- (NSString *)string;
@end
@protocol Pdf
- (instancetype)initWithURL:(NSURL *)url;
- (NSUInteger)pageCount;
- (id<PdfPage>)pageAtIndex:(NSUInteger)index;
@end

static NSString *text_of_pdf(NSURL *url) {
    // Loaded only here, for the first Bloodcast needs none of it.
    [[NSBundle bundleWithPath:@"/System/Library/Frameworks/PDFKit.framework"] load];
    id<Pdf> pdf = [(id<Pdf>)[NSClassFromString(@"PDFDocument") alloc] initWithURL:url];
    NSMutableString *all = [NSMutableString string];
    for (NSUInteger i = 0; i < pdf.pageCount && all.length < INSIDE_MOST; i++) @autoreleasepool { [all appendFormat:@"%@\n", [pdf pageAtIndex:i].string ?: @""]; }
    return all;
}

// The type is said, since macOS would fetch what a page of HTML names that only calls itself a document.
static NSString *text_of_rich(NSURL *url) {
    // Many programs give an RTF the ending of Word.
    char begin[5] = "";
    int fd = open(url.fileSystemRepresentation, O_RDONLY | O_CLOEXEC);
    if (fd >= 0) (void)!read(fd, begin, sizeof begin), close(fd);
    NSAttributedStringDocumentType type = !memcmp(begin, "{\\rtf", sizeof begin) ? NSRTFTextDocumentType : NSDocFormatTextDocumentType;
    return [[NSAttributedString alloc] initWithURL:url options:@{ NSDocumentTypeDocumentOption: type } documentAttributes:nil error:nil].string;
}

// Ends `t` and waits for it, since a task that nobody waits for keeps its pipes. NSTask itself takes much longer to notice the end.
static void stop_task(NSTask *t) {
    pid_t pid = t.processIdentifier;
    if (pid <= 0 || waitpid(pid, NULL, WNOHANG)) return;
    [t terminate];
    for (int i = 0; i < 100; i++) {
        if (waitpid(pid, NULL, WNOHANG)) return;
        usleep(1000);
    }
    kill(pid, SIGKILL);
    waitpid(pid, NULL, 0);
}

// Puts what `names` are in the archive at `path` behind `all`.
static bool add_parts(NSMutableData *all, NSString *path, NSArray<NSString *> *names) {
    NSTask *t = [NSTask new];
    t.executableURL = [NSURL fileURLWithPath:@"/usr/bin/unzip"];
    char *archive = path_for_unzip(path.fileSystemRepresentation);
    t.arguments = [@[@"-p", @(archive)] arrayByAddingObjectsFromArray:names];
    free(archive);
    NSPipe *out = [NSPipe pipe];
    t.standardInput = NSFileHandle.fileHandleWithNullDevice;
    t.standardOutput = out;
    t.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![t launchAndReturnError:nil]) return false;
    for (NSData *some; all.length < 16 * INSIDE_MOST && (some = out.fileHandleForReading.availableData).length;) [all appendData:some];
    [out.fileHandleForReading closeFile];
    stop_task(t);
    return true;
}

static NSData *text_of_parts(NSString *path, const DocumentKind *kind) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (size_t i = 0; i < DOCUMENT_PARTS && kind->parts[i]; i++) [names addObject:@(kind->parts[i])];
    NSMutableData *all = [NSMutableData data];
    return add_parts(all, path, names) && (!kind->more || add_parts(all, path, @[@(kind->more)])) ? all : nil;
}

// What the document at `path` says, folded and on one line, or nil when nothing here could read it.
static NSData *text_of_document(NSString *path) {
    const DocumentKind *kind = document_kind(path.UTF8String);
    NSURL *url = [NSURL fileURLWithPath:path];
    alarm(DOCUMENT_SECONDS);
    NSString *text = kind->how == 'P' ? text_of_pdf(url) : kind->how == 'R' ? text_of_rich(url) : nil;
    NSData *parts = kind->how == 'Z' ? text_of_parts(path, kind) : nil;
    if (kind->how == 'Z' && !parts) return nil;
    NSMutableData *raw = [parts ?: [text.precomposedStringWithCanonicalMapping dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES] mutableCopy] ?: [NSMutableData data];
    [raw appendBytes:"" length:1];
    if (kind->how == 'Z') drop_tags(raw.mutableBytes);
    mend_text(raw.mutableBytes);
    NSMutableData *folded = [NSMutableData dataWithLength:MIN(raw.length + 8, INSIDE_MOST)];
    folded.length = fold(raw.bytes, folded.mutableBytes, folded.length);
    alarm(0);
    return folded;
}

#pragma mark Having documents read

typedef struct { NSTask *task; int to; FILE *from; } Helper;

static void end_helper(Helper *h) {
    if (h->to >= 0) close(h->to);
    if (h->from) fclose(h->from);
    stop_task(h->task);
    *h = (Helper){ nil, -1, NULL };
}

static Helper new_helper(void) {
    Helper h = { nil, -1, NULL };
    const char *self = bloodcast_self_path();
    if (!self) return h;
    NSTask *t = [NSTask new];
    t.executableURL = [NSURL fileURLWithPath:@(self)];
    t.arguments = @[@READER];
    t.qualityOfService = NSQualityOfServiceUserInitiated;
    NSPipe *in = [NSPipe pipe], *out = [NSPipe pipe];
    t.standardInput = in;
    t.standardOutput = out;
    t.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![t launchAndReturnError:nil]) return h;
    int from = fcntl(out.fileHandleForReading.fileDescriptor, F_DUPFD_CLOEXEC, 0);
    h = (Helper){ t, fcntl(in.fileHandleForWriting.fileDescriptor, F_DUPFD_CLOEXEC, 0), from < 0 ? NULL : fdopen(from, "r") };
    [in.fileHandleForWriting closeFile];
    [out.fileHandleForReading closeFile];
    if (h.to >= 0) fcntl(h.to, F_SETNOSIGPIPE, 1);
    if (h.to < 0 || !h.from) end_helper(&h);
    return h;
}

// What `h` says of the document at `path`, to free, or NULL when it ended over it or something newer than `mine` was asked for.
static char *ask_helper(Helper *h, NSString *path, uint64_t mine) {
    NSData *line = [[path stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    char *said = NULL;
    size_t cap = 0;
    if (!write_whole(h->to, line.bytes, line.length)) return NULL;
    struct pollfd come = { fileno(h->from), POLLIN, 0 };
    while (poll(&come, 1, 30) <= 0) if (atomic_load(&g_asked) != mine) return NULL;
    ssize_t n = getline(&said, &cap, h->from);
    char *tab = n > 0 && said[n - 1] == '\n' ? strchr(said, '\t') : NULL;
    if (!tab) return free(said), NULL;
    said[n - 1] = 0;
    memmove(said, tab + 1, strlen(tab + 1) + 1);
    return said;
}

// Has the documents `paths` read, a few at once, and says for each what is in it, or NULL when that took too long or went wrong.
static void read_documents(NSArray<NSString *> *paths, uint64_t mine, void (^said)(NSUInteger at, const char *text)) {
    __block _Atomic NSUInteger next = 0;
    dispatch_apply(MIN(3, paths.count / 4 + 1), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t unused) {
        (void)unused;
        Helper h = { nil, -1, NULL };
        for (NSUInteger i; (i = atomic_fetch_add(&next, 1)) < paths.count && atomic_load(&g_asked) == mine;) {
            @autoreleasepool {
                if (!h.task.running) end_helper(&h), h = new_helper();
                if (!h.task) break;
                char *text = ask_helper(&h, paths[i], mine);
                if (!text && atomic_load(&g_asked) != mine) break;
                // It may be about to end.
                if (!text) end_helper(&h);
                said(i, text);
                free(text);
            }
        }
        end_helper(&h);
    });
}

#pragma mark Looking inside

static NSString *documents_path(void) { return [cache_path().stringByDeletingLastPathComponent stringByAppendingPathComponent:[@"documents" stringByAppendingString:LIST_ENDING]]; }

// Whether a file with this name may have words in it.
static bool may_say(const char *name, NSMutableDictionary<NSString *, NSNumber *> *known) {
    const char *dot = strrchr(name, '.');
    NSString *ending = dot ? @(dot + 1).lowercaseString : @"";
    NSNumber *may = known[ending ?: @""];
    if (may) return may.boolValue;
    char kind = kind_of(tree_of(ending ?: @""), [@"a." stringByAppendingString:ending ?: @""], 0);
    known[ending ?: @""] = @(kind == 't' || kind == 'o');
    return kind == 't' || kind == 'o';
}

// What a search looks for, and what is known of the texts before it. `known`: only those that were read before.
typedef struct { Words words; Beginnings begin; Marks marks; KeptTexts kept; bool known; } Sought;
// `read`: its marks are not known yet.
typedef struct { ListedFile file; bool read; } Candidate;

static int newest_changed_first(const void *a, const void *b) {
    const ListedFile *x = &((const Candidate *)a)->file, *y = &((const Candidate *)b)->file;
    return x->changed != y->changed ? (x->changed < y->changed ? 1 : -1) : (x->name > y->name) - (x->name < y->name);
}

// Goes from one file to the next. Those of a folder are in one piece.
typedef struct { uint32_t folder; uint64_t hash; } InFolder;

static uint64_t key_of_listed(const List *l, const ListedFile *e, InFolder *in) {
    char path[PATH_MAX];
    if (in->folder != e->folder) *in = (InFolder){ e->folder, hash_of(listed_path(l, e->folder, path, sizeof path) ? path : "") };
    return mark_key(hash_on(in->hash, l->names + NAME_AT(*e)), e->stamp);
}

// The files that may have the words in them, the newest first.
static Candidate *readable_files(const List *l, const bool *unwanted, const Sought *s, size_t *count) {
    size_t each = 8192, parts = (l->file_count + each - 1) / each;
    Candidate *all = malloc(MAX(l->file_count, 1) * sizeof *all);
    size_t *in_part = calloc(MAX(parts, 1), sizeof *in_part);
    if (!all || !in_part) abort();
    dispatch_apply(parts, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t k) {
        NSMutableDictionary<NSString *, NSNumber *> *known = [NSMutableDictionary dictionary];
        InFolder in = { NO_FOLDER, 0 };
        for (size_t i = k * each; i < MIN((k + 1) * each, l->file_count); i++) {
            @autoreleasepool {
                ListedFile e = l->files[i];
                const char *name = l->names + NAME_AT(e);
                if (e.name & IS_FOLDER || (unwanted && unwanted[e.folder]) || !may_say(name, known)) continue;
                Marked is = document_kind(name) ? MAY_SAY : marked(&s->marks, key_of_listed(l, &e, &in), &s->begin);
                if (is != LACKS_IT && !(s->known && is == NOT_READ)) all[k * each + in_part[k]++] = (Candidate){ e, is == NOT_READ };
            }
        }
    });
    *count = 0;
    for (size_t k = 0; k < parts; k++) {
        memmove(all + *count, all + k * each, in_part[k] * sizeof *all);
        *count += in_part[k];
    }
    free(in_part);
    qsort(all, *count, sizeof *all, newest_changed_first);
    return all;
}

static NSString *marks_path(bool mac) { return [cache_path().stringByDeletingLastPathComponent stringByAppendingPathComponent:[mac ? @"marks-mac" : @"marks-home" stringByAppendingString:LIST_ENDING]]; }

// The marks without those of files that are in none of `l`, or in folders that are left out.
static void tidy_marks(const List *l, Marks *m, const char *file, NSArray<NSString *> *places, uint64_t left_out) {
    if (!is_outworn(m, l->file_count, left_out)) return;
    bool *unwanted = unwanted_folders(l, places, nil);
    uint64_t *keys = malloc(MAX(l->file_count, 1) * sizeof *keys);
    if (!keys) abort();
    size_t count = 0;
    InFolder in = { NO_FOLDER, 0 };
    for (size_t i = 0; i < l->file_count && m->map; i++) if (!(unwanted && unwanted[l->files[i].folder])) keys[count++] = key_of_listed(l, &l->files[i], &in);
    renew_marks(file, left_out, m, keys, count);
    free(keys), free(unwanted);
}

typedef enum { SAYS_NO, SAYS_SO, UNREAD } Said;
typedef struct { Said said; time_t changed; off_t size; int64_t stamp; } Looked;

static Said look_into(const char *path, const Sought *s, char *raw, char *folded, struct stat *st, Added *marks) {
    if (!document_kind(path)) return file_says(path, &s->words, raw, folded, st, marks) ? SAYS_SO : SAYS_NO;
    // What is only in iCloud stays there.
    if (lstat(path, st) || !S_ISREG(st->st_mode) || st->st_size > DOCUMENT_MOST || st->st_flags & SF_DATALESS) return SAYS_NO;
    const char *text = kept_text(&s->kept, path, text_stamp(st));
    if ((text && !document_says(text, &s->words)) || access(path, R_OK)) return SAYS_NO;
    return text ? SAYS_SO : s->known || is_given_up(path, text_stamp(st)) ? SAYS_NO : UNREAD;
}

static NSArray<NSString *> *lines_of(NSDictionary<NSNumber *, NSString *> *found) {
    NSArray<NSNumber *> *order = [found.allKeys sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSNumber *at in order) if (lines.count < kListed) [lines addObject:found[at]];
    return lines;
}

// Files in the list that have every word of the query in them. `mac`: it is the list of the whole Mac. `known`: only of texts that were
// read before. `so_far` gets those that are found already, now and then.
static NSArray<NSString *> *find_inside_listed(const List *l, bool mac, bool known, NSString *query, NSString *place, uint64_t mine, void (^so_far)(NSArray<NSString *> *lines)) {
    NSArray<NSString *> *places = [place componentsSeparatedByString:@"\x1F"];
    Sought sought = { .known = known };
    split_words(&sought.words, query.precomposedStringWithCanonicalMapping.UTF8String ?: "");
    if (!sought.words.count) return @[];
    g_cut_short = false;
    NSString *kept_in = documents_path(), *marked_in = marks_path(mac);
    [NSFileManager.defaultManager createDirectoryAtPath:kept_in.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:nil];
    uint64_t left_out = hash_of([place substringFromIndex:places[0].length].UTF8String);
    sought.begin = beginnings_of(&sought.words);
    sought.marks = open_marks(marked_in.fileSystemRepresentation);
    if (!known) tidy_marks(l, &sought.marks, marked_in.fileSystemRepresentation, places, left_out);
    sought.kept = current_texts(kept_in.fileSystemRepresentation);
    const Sought *s = &sought;
    bool *unwanted = unwanted_folders(l, places, scope_for(places[0]));
    size_t count, each = 32, at = 0;
    Candidate *files = readable_files(l, unwanted, s, &count);
    NSMutableDictionary<NSNumber *, NSString *> *found = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *unread = [NSMutableArray array];
    NSMutableArray<NSArray<NSNumber *> *> *unread_as = [NSMutableArray array];
    NSString *(^path_at)(size_t) = ^NSString *(size_t i) {
        char path[PATH_MAX];
        return listed_path(l, files[i].file.folder, path, sizeof path) && strlcat(path, l->names + NAME_AT(files[i].file), sizeof path) < sizeof path ? @(path) : nil;
    };
    __block CFAbsoluteTime next = CFAbsoluteTimeGetCurrent() + 0.1;
    __block NSUInteger told = 0;
    void (^tell)(void) = ^{
        if (found.count == told || CFAbsoluteTimeGetCurrent() < next) return;
        told = found.count;
        next = CFAbsoluteTimeGetCurrent() + 0.3;
        so_far(lines_of(found));
    };
    __block Added fresh = {};
    Looked *looked = calloc(each * 32, sizeof *looked);
    if (!looked) abort();
    while (at < count && found.count < kListed && atomic_load(&g_asked) == mine) {
        size_t from = at, to = MIN(count, at + each * 32);
        dispatch_apply((to - from + each - 1) / each, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t part) {
            int was_fetched = getiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD);
            setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_OFF);
            char path[PATH_MAX], *raw = malloc(INSIDE_MOST + 1), *folded = malloc(INSIDE_MOST + 8);
            Added marks = {};
            if (!raw || !folded) abort();
            for (size_t i = from + part * each; i < MIN(to, from + (part + 1) * each); i++) {
                looked[i - from].said = SAYS_NO;
                struct stat st;
                if (atomic_load(&g_asked) != mine || !listed_path(l, files[i].file.folder, path, sizeof path) || strlcat(path, l->names + NAME_AT(files[i].file), sizeof path) >= sizeof path) continue;
                Said said = look_into(path, s, raw, folded, &st, files[i].read ? &marks : NULL);
                if (said != SAYS_NO) looked[i - from] = (Looked){ said, st.st_mtime, st.st_size, text_stamp(&st) };
            }
            @synchronized (found) { add_bytes(&fresh, marks.data, marks.len); }
            free(raw), free(folded), free(marks.data);
            setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD, was_fetched);
        });
        for (; at < to; at++) {
            Looked *one = &looked[at - from];
            NSString *path = one->said == SAYS_NO ? nil : path_at(at);
            if (!path || is_clutter(path) || is_left_out(path, places)) continue;
            if (one->said == UNREAD) [unread addObject:path], [unread_as addObject:@[@(at), @(one->changed), @(one->size), @(one->stamp)]];
            else found[@(at)] = line_for(path, kind_listed(path, false, one->size), [NSDate dateWithTimeIntervalSince1970:one->changed], one->size);
        }
        keep_marks(marked_in.fileSystemRepresentation, left_out, &fresh);
        tell();
    }
    read_documents(unread, mine, ^(NSUInteger i, const char *text) {
        NSString *path = unread[i];
        time_t changed = unread_as[i][1].longValue;
        long long size = unread_as[i][2].longLongValue, stamp = unread_as[i][3].longLongValue;
        if (!text) return give_up(path.fileSystemRepresentation, stamp);
        bool fits = document_says(text, &s->words);
        @synchronized (found) {
            keep_text(kept_in.fileSystemRepresentation, stamp, path.fileSystemRepresentation, text);
            if (fits) found[unread_as[i][0]] = line_for(path, kind_listed(path, false, size), [NSDate dateWithTimeIntervalSince1970:changed], size);
            tell();
        }
    });
    close_texts(&sought.kept), close_marks(&sought.marks);
    free(looked), free(files), free(unwanted), free(fresh.data);
    return lines_of(found);
}
