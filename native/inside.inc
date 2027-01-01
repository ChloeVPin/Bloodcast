// The words inside files: plain texts are read each time, but for those whose marks say that a word is not in them, and the words of
// documents, which take longer, are kept in a file.
// Needs names.inc.
#include "charset.h"
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <strings.h>
#include <sys/file.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

// As much of a text is looked at, and no plain text that is larger.
#define INSIDE_MOST (1 << 20)
#define DOCUMENT_MOST (200ll << 20)

#ifndef O_NOATIME
#define O_NOATIME 0
#endif

static bool says(const char *text, const Words *w) {
    for (int i = 0; i < w->count; i++) {
        const char *at = strstr(text, w->words[i]);
        while (at && !starts_word(text, at)) at = strstr(at + 1, w->words[i]);
        if (!at) return false;
    }
    return true;
}

// A text that may say it was met since this was last false, but it is longer than what is looked at.
static _Atomic bool g_cut_short;

// The same for what is kept of a document.
static bool document_says(const char *text, const Words *w) {
    if (says(text, w)) return true;
    if (strlen(text) + 16 > INSIDE_MOST) g_cut_short = true;
    return false;
}

// 'l' and 'b' for UTF-16 with the little or the big end first, which often says so and otherwise has every other byte empty. 0 for any other text.
static char wide_text(const uint8_t *c, size_t len) {
    if (len >= 2 && c[0] + c[1] == 0xFF + 0xFE && c[0] != c[1]) return c[0] == 0xFF ? 'l' : 'b';
    size_t pairs = len / 2, first = 0, second = 0;
    for (size_t i = 0; i < pairs; i++) first += !c[2 * i], second += !c[2 * i + 1];
    return second * 4 > pairs * 3 && first * 4 < pairs ? 'l' : first * 4 > pairs * 3 && second * 4 < pairs ? 'b' : 0;
}

// Puts what `from` says into `to` as UTF-8, as far as it fits. It is UTF-16 when `wide` says so, and otherwise Windows-1252, which is Latin-1 with more signs.
static void write_as_utf8(const uint8_t *from, size_t len, char wide, char *to, size_t cap) {
    static const uint16_t signs[32] = { 0x20AC, 0x81, 0x201A, 0x192, 0x201E, 0x2026, 0x2020, 0x2021, 0x2C6, 0x2030, 0x160, 0x2039, 0x152, 0x8D, 0x17D, 0x8F,
        0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x2DC, 0x2122, 0x161, 0x203A, 0x153, 0x9D, 0x17E, 0x178 };
    size_t n = 0, each = wide ? 2 : 1, low = wide == 'b';
    for (size_t i = 0; i + each <= len && n + 5 < cap; i += each) {
        uint32_t u = wide ? from[i + low] | (uint32_t)from[i + !low] << 8 : from[i];
        if (!wide && u >= 0x80 && u < 0xA0) u = signs[u - 0x80];
        if (u >> 10 == 0x36 && i + 4 <= len) i += 2, u = 0x10000 + ((u & 1023) << 10) + ((from[i + low] | (uint32_t)from[i + !low] << 8) & 1023);
        if (u != 0xFEFF) n += put_letter(to + n, u);
    }
    to[n] = 0;
}

static bool write_whole(int fd, const char *data, size_t len) {
    while (len) {
        ssize_t n = write(fd, data, len);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return false;
        data += n, len -= (size_t)n;
    }
    return true;
}

#include "marks.inc"

#ifdef __APPLE__
#define CHANGE_OF(st) ((st)->st_ctimespec)
#else
#define CHANGE_OF(st) ((st)->st_ctim)
#endif

// Whether the text file at `path` has every word. `raw` and `folded` have room for the longest one that is read. Its marks go to `marks`, unless that is NULL.
static bool file_says(const char *path, const Words *w, char *raw, char *folded, struct stat *st, Added *marks) {
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC | O_NOATIME);
    if (fd < 0) fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return false;
    size_t len = 0;
    char wide = 0;
    bool there = fstat(fd, st) == 0 && S_ISREG(st->st_mode), whole = marks && there && st->st_size <= INSIDE_MOST && time(NULL) - CHANGE_OF(st).tv_sec >= SETTLED_SECONDS;
    if (there && st->st_size > INSIDE_MOST && !g_cut_short) {
        ssize_t n = read(fd, raw, 4096);
        if (n > 0 && (!memchr(raw, 0, (size_t)n) || wide_text((uint8_t *)raw, (size_t)n))) g_cut_short = true;
    }
    if (there && st->st_size <= INSIDE_MOST) {
        while (len < INSIDE_MOST) {
            ssize_t n = read(fd, raw + len, len ? INSIDE_MOST - len : 4096);
            if (n < 0 && errno == EINTR) continue;
            if (n < 0) whole = false;
            if (n <= 0) break;
            if (!len) wide = wide_text((uint8_t *)raw, (size_t)n);
            // Only a text has no such byte, and most others have one at once.
            if (!wide && memchr(raw + len, 0, (size_t)n)) { len = 0; break; }
            len += (size_t)n;
        }
    }
    close(fd);
    raw[len] = 0;
    uint64_t key = whole ? mark_key(hash_of(path), change_stamp(CHANGE_OF(st))) : 0, bits[MARKS_MOST / 8];
    if (!len) {
        if (whole) add_mark(marks, key, NULL, 0);
        return false;
    }
    if (wide || !is_utf8((uint8_t *)raw, len)) write_as_utf8((uint8_t *)raw, len, wide, folded, INSIDE_MOST), strcpy(raw, folded);
    fold(raw + (strncmp(raw, "\xEF\xBB\xBF", 3) ? 0 : 3), folded, INSIDE_MOST + 8);
    if (whole) add_mark(marks, key, bits, marks_of(folded, bits));
    return says(folded, w);
}

// --- Documents

#define DOCUMENT_PARTS 6

// What is in `more` is read behind the `parts`, wherever it stands in the archive.
typedef struct { const char *endings; char how; const char *parts[DOCUMENT_PARTS], *more; } DocumentKind;

// How the text of a document is got at: P as a PDF, Z from the `parts` of an archive, R as macOS reads it. NULL for any other file.
static const DocumentKind *document_kind(const char *name) {
    static const DocumentKind all[] = {
        { "pdf", 'P', {} },
        // Word on the web calls the first one document2.xml.
        { "docx docm dotx dotm", 'Z', { "word/document*.xml", "word/footnotes.xml", "word/endnotes.xml", "word/comments.xml", "word/header*.xml", "word/footer*.xml" } },
        { "xlsx xlsm xltx xltm", 'Z', { "xl/workbook.xml", "xl/sharedStrings.xml", "xl/comments*.xml" }, "xl/worksheets/*.xml" },
        { "pptx pptm ppsx ppsm potx potm", 'Z', { "ppt/slides/slide*.xml", "ppt/notesSlides/*.xml", "ppt/comments/*.xml", "ppt/diagrams/data*.xml" } },
        { "odt ott", 'Z', { "content.xml", "styles.xml" } }, { "ods ots odp otp odg otg", 'Z', { "content.xml" } }, { "epub", 'Z', { "*.xhtml", "*.html", "*.htm" } }, { "rtf doc", 'R', {} },
    };
    const char *dot = strrchr(name, '.');
    size_t len = dot ? strlen(++dot) : 0;
    for (size_t i = 0; len && i < sizeof all / sizeof *all; i++)
        for (const char *end = all[i].endings; *end; end += strcspn(end, " "), end += *end == ' ') if (strcspn(end, " ") == len && !strncasecmp(dot, end, len)) return &all[i];
    return NULL;
}

// The path of an archive as unzip has to be told it, to free. It takes signs such as [ in the name of a file for a pattern, and would
// open "plan 1.docx" for "plan [1].docx". Those of a folder it leaves alone.
static char *path_for_unzip(const char *path) {
    const char *name = strrchr(path, '/');
    char *out = malloc(strlen(path) * 4 + 1), *to = out;
    if (!out) abort();
    name = name ? name + 1 : path;
    bool pattern = strpbrk(name, "[*?");
    for (const char *c = path; *c; c++) {
        if (!pattern || c < name || !strchr("[*?\\", *c)) { *to++ = *c; continue; }
        *to++ = '[';
        if (*c == '\\') *to++ = '\\';
        *to++ = *c, *to++ = ']';
    }
    *to = 0;
    return out;
}

// Whether a word can't go on behind the tag at `tag`. Word cuts one into pieces where its look changes.
static bool parts_words(const char *tag, size_t len) {
    static const char *const names[] = { "p", "br", "cr", "tab", "ptab", "si", "c", "author", "text", "tc", "tr", "td", "th", "li", "dt", "dd", "div", "s", "title", "h", "h1", "h2", "h3", "h4", "h5", "h6", "line-break", "table-cell" };
    if (len && *tag == '/') tag++, len--;
    size_t n = 0;
    while (n < len && !strchr(" \t\r\n/>", tag[n])) if (tag[n++] == ':') tag += n, len -= n, n = 0;
    for (size_t i = 0; i < sizeof names / sizeof *names; i++) if (strlen(names[i]) == n && !strncasecmp(names[i], tag, n)) return true;
    return false;
}

// Whether the tag that begins at `tag` is called `name`, which may say where it comes from: w:p.
static bool is_tag(const char *tag, const char *name) {
    size_t len = strlen(name);
    return *tag == '<' && !strncasecmp(tag + 1, name, len) && strchr(" \t\r\n/>", tag[1 + len]);
}

// Where `what` stands in the tag from `tag` to `end`, or NULL.
static const char *in_tag(const char *tag, const char *end, const char *what) { return memmem(tag, (size_t)(end - tag), what, strlen(what)); }

// The name of a sheet, which stands in its tag from `tag` to `end`, or NULL for any other tag.
static const char *sheet_name(const char *tag, const char *end, bool tables) {
    const char *key = is_tag(tag, "sheet") || is_tag(tag, "x:sheet") ? " name=\"" : tables && is_tag(tag, "table:table") ? " table:name=\"" : NULL;
    const char *at = key ? in_tag(tag, end, key) : NULL;
    return at ? at + strlen(key) : NULL;
}

// Leaves only the text of XML or HTML, in its place.
static void drop_tags(char *text) {
    static const struct { const char *name, *is; } signs[] = { { "&amp;", "&" }, { "&lt;", "<" }, { "&gt;", ">" }, { "&quot;", "\"" }, { "&apos;", "'" }, { "&nbsp;", " " } };
    // What is in these nobody sees: looks, numbers and formulas of cells, what Word fills in, and what moves on a slide.
    static const char *const unseen[] = { "style", "script", "v", "x:v", "f", "x:f", "w:instrText", "p:attrName" };
    char *to = text;
    const char *quote = NULL, *behind = NULL;
    // A formula in the cell makes a text.
    bool says = false, tables = strstr(text, "<office:spreadsheet");
    for (const char *c = text; *c;) {
        if (c == quote) { *to++ = ' ', c = behind, quote = NULL; continue; }
        if (*c == '<') {
            const char *end = strchr(c, '>'), *closed = NULL;
            if (!end) break;
            if (is_tag(c, "c") || is_tag(c, "x:c")) says = in_tag(c, end, " t=\"str\"");
            const char *name = sheet_name(c, end, tables);
            if (name && (quote = strchr(name, '"')) && quote < end) { *to++ = ' ', c = name, behind = end + 1; continue; }
            quote = NULL;
            for (size_t i = 0; i < sizeof unseen / sizeof *unseen && !closed; i++) if (is_tag(c, unseen[i])) closed = unseen[i];
            if (says && (is_tag(c, "v") || is_tag(c, "x:v"))) closed = NULL;
            if (is_tag(c, "w:noBreakHyphen")) *to++ = '-';
            else if (parts_words(c + 1, (size_t)(end - c - 1))) *to++ = ' ';
            c = end + 1;
            if (closed && end[-1] != '/') while (*c && !(*c == '<' && c[1] == '/' && !strncasecmp(c + 2, closed, strlen(closed)))) c++;
            continue;
        }
        if (*c == '&') {
            size_t i = 0;
            while (i < sizeof signs / sizeof *signs && strncmp(c, signs[i].name, strlen(signs[i].name))) i++;
            if (i < sizeof signs / sizeof *signs) { *to++ = *signs[i].is, c += strlen(signs[i].name); continue; }
            char *end = NULL;
            unsigned long u = c[1] == '#' ? c[2] == 'x' || c[2] == 'X' ? strtoul(c + 3, &end, 16) : strtoul(c + 2, &end, 10) : 0;
            if (end && *end == ';' && end - c < 12) { to += put_letter(to, (uint32_t)(u > 0x10FFFF ? 0 : u)), c = end + 1; continue; }
        }
        *to++ = *c++;
    }
    *to = 0;
}

// Puts together what printing took apart, in its place: letters that share one sign, and words at the end of a line.
static void mend_text(char *text) {
    static const char *const joined[] = { "ff", "fi", "fl", "ffi", "ffl" };
    char *to = text;
    for (const char *c = text; *c;) {
        const uint8_t *u = (const uint8_t *)c;
        if (u[0] == 0xEF && u[1] == 0xAC && u[2] >= 0x80 && u[2] <= 0x84) { for (const char *one = joined[u[2] - 0x80]; *one;) *to++ = *one++; c += 3; }
        else if (u[0] == 0xC2 && u[1] == 0xAD) c += 2;
        else if (u[0] == 0xC2 && u[1] == 0xA0) *to++ = ' ', c += 2;
        else if (*c == '-' && c[1] == '\n' && c > text && (uint8_t)(c[-1] | 32) >= 'a' && c[2] >= 'a' && c[2] <= 'z') c += 2;
        else *to++ = (uint8_t)*c < ' ' ? ' ' : *c, c++;
    }
    *to = 0;
}

// --- What documents say, between two searches

// Goes up when the same document would say something else, and is how the file begins.
static const char kept_form[] = "4\0/\0";

// The file has for each: what `text_stamp` makes of it, its path and its folded text, each with a zero behind.
typedef struct { const char *path, *text; int64_t changed; } KeptText;
typedef struct { char *map; size_t size; KeptText *all; size_t count; } KeptTexts;

// Two saves can fall into one second, and a tool can put the old date back.
static int64_t text_stamp(const struct stat *st) {
#ifdef __APPLE__
    struct timespec changed = st->st_mtimespec;
#else
    struct timespec changed = st->st_mtim;
#endif
    return (int64_t)((uint64_t)changed.tv_sec * 1000000000u + (uint64_t)changed.tv_nsec + (uint64_t)st->st_size);
}

static int by_path(const void *a, const void *b) {
    const KeptText *x = a, *y = b;
    int order = strcmp(x->path, y->path);
    return order ? order : (x->changed > y->changed) - (x->changed < y->changed);
}

static void close_texts(KeptTexts *k) {
    if (k->map) munmap(k->map, k->size);
    free(k->all);
    *k = (KeptTexts){};
}

static bool write_text(int fd, int64_t changed, const char *path, const char *text) {
    char when[24];
    int n = snprintf(when, sizeof when, "%lld", (long long)changed);
    return write_whole(fd, when, (size_t)n + 1) && write_whole(fd, path, strlen(path) + 1) && write_whole(fd, text, strlen(text) + 1);
}

// Keeps what the document at `path` says behind the others in `file`.
static void keep_text(const char *file, int64_t changed, const char *path, const char *text) {
    int fd = open(file, O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW | O_CLOEXEC, 0600);
    struct stat before;
    if (fd < 0) return;
    // The search before this one may still be at it.
    while (flock(fd, LOCK_EX) && errno == EINTR) {}
    // Half of one would spoil all that come after it.
    if (fstat(fd, &before) == 0 && !((before.st_size || write_whole(fd, kept_form, sizeof kept_form)) && write_text(fd, changed, path, text)) && ftruncate(fd, before.st_size)) unlink(file);
    close(fd);
}

static KeptTexts open_texts(const char *file) {
    KeptTexts k = {};
    size_t cap = 0;
    int fd = open(file, O_RDONLY | O_CLOEXEC);
    struct stat st;
    if (fd >= 0 && fstat(fd, &st) == 0 && st.st_size > 0) {
        char *map = mmap(NULL, (size_t)st.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
        if (map != MAP_FAILED) k.map = map, k.size = (size_t)st.st_size;
    }
    if (fd >= 0) close(fd);
    const char *end = k.map + k.size;
    if (!k.map || end[-1] || k.size < sizeof kept_form || memcmp(k.map, kept_form, sizeof kept_form)) return close_texts(&k), k;
    for (const char *at = k.map + sizeof kept_form; at < end;) {
        const char *path = at + strlen(at) + 1, *text = path < end ? path + strlen(path) + 1 : end;
        if (text >= end || *path != '/') return close_texts(&k), k;
        if (k.count == cap) {
            cap = cap ? cap * 2 : 256;
            k.all = realloc(k.all, cap * sizeof *k.all);
            if (!k.all) abort();
        }
        k.all[k.count++] = (KeptText){ path, text, strtoll(at, NULL, 10) };
        at = text + strlen(text) + 1;
    }
    qsort(k.all, k.count, sizeof *k.all, by_path);
    return k;
}

static const char *kept_text(const KeptTexts *k, const char *path, int64_t changed) {
    const KeptText *found = k->count ? bsearch(&(KeptText){ path, NULL, changed }, k->all, k->count, sizeof *k->all, by_path) : NULL;
    return found ? found->text : NULL;
}

// The texts in `file`, without those of documents that are gone or have changed.
static KeptTexts current_texts(const char *file) {
    KeptTexts k = open_texts(file);
    if (!k.map) return unlink(file), k;
    size_t stay = 0, all = k.count;
    for (size_t i = 0; i < all; i++) {
        struct stat st;
        if (lstat(k.all[i].path, &st) == 0 && text_stamp(&st) == k.all[i].changed && (!stay || by_path(&k.all[stay - 1], &k.all[i]))) k.all[stay++] = k.all[i];
    }
    k.count = stay;
    if (stay == all) return k;
    char fresh[4200];
    snprintf(fresh, sizeof fresh, "%s.new", file);
    unlink(fresh);
    int fd = open(fresh, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    bool whole = fd >= 0 && write_whole(fd, kept_form, sizeof kept_form);
    for (size_t i = 0; i < stay && whole; i++) whole = write_text(fd, k.all[i].changed, k.all[i].path, k.all[i].text);
    if (fd >= 0) whole = close(fd) == 0 && whole;
    // What a document said goes with it, even when there is no room for a new file.
    if (!whole || rename(fresh, file)) unlink(fresh), unlink(file);
    return k;
}

// --- Documents that could not be read, as when that took too long. They are left alone for a while and then tried again.

#define GIVEN_UP_SECONDS 600

static struct { uint64_t what; time_t since; } given_up[256];
static size_t next_given_up;
static pthread_mutex_t given_up_lock = PTHREAD_MUTEX_INITIALIZER;

static uint64_t given_up_as(const char *path, int64_t changed) {
    uint64_t h = 14695981039346656037ull ^ (uint64_t)changed;
    for (const char *c = path; *c; c++) h = (h ^ (uint8_t)*c) * 1099511628211ull;
    return h;
}

static time_t seconds_now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec;
}

static void give_up(const char *path, int64_t changed) {
    pthread_mutex_lock(&given_up_lock);
    given_up[next_given_up].what = given_up_as(path, changed), given_up[next_given_up].since = seconds_now();
    next_given_up = (next_given_up + 1) % (sizeof given_up / sizeof *given_up);
    pthread_mutex_unlock(&given_up_lock);
}

static bool is_given_up(const char *path, int64_t changed) {
    uint64_t what = given_up_as(path, changed);
    bool is = false;
    pthread_mutex_lock(&given_up_lock);
    for (size_t i = 0; i < sizeof given_up / sizeof *given_up && !is; i++) is = given_up[i].what == what && seconds_now() - given_up[i].since < GIVEN_UP_SECONDS;
    pthread_mutex_unlock(&given_up_lock);
    return is;
}
