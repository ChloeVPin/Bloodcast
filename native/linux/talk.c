// One list of answers for the whole question. Blood decides what an extension may ask for, and when to ask it again.
#include "talk.h"
#include <errno.h>
#include <fcntl.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct Answer {
    struct Answer *next;
    struct Talk *talk;
    bool pending, discarded;
    Tool *tool;
    int folder, error;
    char *save;
    Text body;
} Answer;

typedef struct Talk {
    struct Talk *next;
    uint64_t number;
    Answer *first, **end;
    // The place that the next answer goes to, or NULL for a new one.
    Answer *redo;
} Talk;
static Talk *talks;

static Talk *find(uint64_t number) {
    for (Talk *t = talks; t; t = t->next) if (t->number == number) return t;
    return NULL;
}

uint64_t bloodcast_talk_open(void) {
    static uint64_t last;
    Talk *t = calloc(1, sizeof *t);
    if (!t) abort();
    t->number = ++last;
    t->end = &t->first;
    t->next = talks;
    talks = t;
    return t->number;
}

uint64_t bloodcast_talk_ready(uint64_t talk) {
    Talk *t = find(talk);
    if (!t) return 0;
    for (Answer *a = t->first; a; a = a->next) if (a->pending) return 0;
    return 1;
}

static Answer *answer_at(uint64_t talk, uint64_t at) {
    Talk *t = find(talk);
    Answer *a = t ? t->first : NULL;
    while (a && at--) a = a->next;
    return a;
}

// 0 when what came at the place `at` can be read, the status that a site refused it with, or 1.
uint64_t bloodcast_talk_failed(uint64_t talk, uint64_t at) {
    Answer *a = answer_at(talk, at);
    return !a || a->pending ? 1 : (uint64_t)-a->error;
}

uint64_t bloodcast_talk_read(uint64_t talk, uint64_t at, uint8_t *out, size_t cap) {
    Answer *a = answer_at(talk, at);
    if (!a || a->pending || a->error || a->body.len > cap) return 0;
    if (a->body.len) memcpy(out, a->body.data, a->body.len);
    return a->body.len;
}

// What is wanted next answers at the place `at`, in place of what came there.
void bloodcast_talk_redo(uint64_t talk, uint64_t at) {
    Answer *a = answer_at(talk, at);
    if (a && !a->pending) find(talk)->redo = a;
}

static void drop(Answer *a) {
    if (a->folder >= 0) close(a->folder);
    free(a->save);
    free(a->body.data);
    free(a);
}

void bloodcast_talk_close(uint64_t talk) {
    Talk **at = &talks;
    while (*at && (*at)->number != talk) at = &(*at)->next;
    Talk *t = *at;
    if (!t) return;
    *at = t->next;
    for (Answer *a = t->first, *next; a; a = next) {
        next = a->next;
        if (!a->pending) drop(a);
        else {
            a->discarded = true;
            if (a->tool) bloodcast_cancel_tool(a->tool);
        }
    }
    free(t);
}

// The callback owns a place until it answers, even if the talk ends first.
static Answer *place(uint64_t talk) {
    Talk *t = find(talk);
    if (!t) return NULL;
    if (t->redo) {
        Answer *old = t->redo;
        t->redo = NULL;
        free(old->body.data);
        old->body = (Text){};
        old->error = -1;
        return old;
    }
    Answer *a = calloc(1, sizeof *a);
    if (!a) abort();
    a->folder = -1;
    a->error = -1;
    a->talk = t;
    *t->end = a;
    t->end = &a->next;
    return a;
}

// The parts borrow the input. A final empty part still has its own zero byte.
static size_t parts_of(const uint8_t *bytes, size_t len, char **out, size_t most) {
    size_t n = 0;
    if (len && bytes[len - 1]) return 0;
    for (size_t at = 0; at < len; at += strlen((char *)bytes + at) + 1) {
        if (n == most) return 0;
        out[n++] = (char *)bytes + at;
    }
    out[n] = NULL;
    return n;
}

// Pin each directory in turn. O_NOFOLLOW on just the last name would let a link higher up choose where we write.
#define DIRECTORY (O_DIRECTORY | O_NOFOLLOW | O_RDONLY | O_CLOEXEC)
static int directory(const char *path) {
    if (*path != '/') return -1;
    char *copy = strdup(path + 1), *rest = copy;
    if (!copy) abort();
    int fd = open("/", DIRECTORY);
    for (char *name; fd >= 0 && (name = strsep(&rest, "/"));) {
        if (!*name) continue;
        int next = !strcmp(name, ".") || !strcmp(name, "..") ? -1 : openat(fd, name, DIRECTORY);
        close(fd);
        fd = next;
    }
    free(copy);
    return fd;
}

static bool write_all(int fd, const void *bytes, size_t len) {
    for (size_t at = 0; at < len;) {
        ssize_t n = write(fd, (const char *)bytes + at, len - at);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return false;
        at += (size_t)n;
    }
    return true;
}

// Never open an existing file for writing, even a regular file could be a hard link.
static bool keep(int folder, const char *name, Text *body) {
    struct stat st;
    if (fstatat(folder, name, &st, AT_SYMLINK_NOFOLLOW) == 0) {
        if (!S_ISREG(st.st_mode) || st.st_nlink != 1) return false;
    } else if (errno != ENOENT) return false;
    static unsigned number;
    char temp[64];
    snprintf(temp, sizeof temp, ".save-%d-%u", (int)getpid(), ++number);
    int fd = openat(folder, temp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return false;
    bool ok = write_all(fd, body->data, body->len);
    if (!close(fd) && ok && !renameat(folder, temp, folder, name)) return true;
    unlinkat(folder, temp, 0);
    return false;
}

static void fill(Text *body, int code, void *data) {
    Answer *a = data;
    if (a->discarded) { drop(a); return; }
    a->pending = false;
    a->tool = NULL;
    size_t all = a->save ? 0 : body->len;
    for (Answer *one = a->talk->first; one; one = one->next) all += one->body.len;
    if (code >= 300) a->error = -code;
    else if (code >= 200 && body->len <= MOST_CAME && all <= MOST_IN_ALL) {
        if (!a->save) {
            a->body = *body;
            *body = (Text){};
            a->error = 0;
        } else if (keep(a->folder, a->save, body)) {
            a->body.data = a->save;
            a->body.len = strlen(a->save);
            a->save = NULL;
            a->error = 0;
        }
    }
    if (a->folder >= 0) close(a->folder), a->folder = -1;
}

// Where the answer is kept, when it is to be a file. Returns false when it can't be one.
static bool to_file(Answer *a, char *const *p) {
    if (!*p[5]) return true;
    if (*p[5] == '.' || strchr(p[5], '/') || strlen(p[5]) > 100) return false;
    a->folder = directory(p[4]);
    if (a->folder < 0) return false;
    a->save = strdup(p[5]);
    if (!a->save) abort();
    return true;
}

void bloodcast_talk_fetch(uint64_t talk, const uint8_t *bytes, size_t len) {
    Answer *a = place(talk);
    char *p[7];
    if (!a || parts_of(bytes, len, p, 6) != 6 || !to_file(a, p)) return;
    a->pending = true;
    bloodcast_fetch_for(p, MOST_CAME, fill, a);
}

// After the six parts come the folder with the secrets, and four for each piece (sent.h).
void bloodcast_talk_send(uint64_t talk, const uint8_t *bytes, size_t len) {
    Answer *a = place(talk);
    char *p[104];
    size_t count = a ? parts_of(bytes, len, p, 103) : 0;
    if (count < 11 || !to_file(a, p)) return;
    a->pending = true;
    // What is left out is the body, the folder and the name.
    p[4] = p[1], p[5] = p[2], p[3] = p[0];
    bloodcast_send_for(p + 3, count - 3, MOST_CAME, fill, a);
}

void bloodcast_talk_tool(uint64_t talk, const uint8_t *bytes, size_t len) {
    Answer *a = place(talk);
    char *p[104]; // folder, input, tool, up to 100 arguments, NULL
    if (!a || parts_of(bytes, len, p, 103) < 3 || !*p[2] || strchr(p[2], '/')) return;
    int fd = *p[0] ? directory(p[0]) : AT_FDCWD;
    if (*p[0] && fd < 0) return;
    a->tool = bloodcast_tool(fd, p[1], p + 2, fill, a);
    a->pending = a->tool != NULL;
    if (fd >= 0) close(fd);
}

void bloodcast_talk_script(uint64_t talk, const uint8_t *bytes, size_t len) {
    (void)bytes, (void)len;
    place(talk); // There is no AppleScript on Linux.
}

// Write directly to the input file. Six answers in each of eight rounds can be a lot to copy again.
static bool part(int fd, const void *bytes, size_t len, int error) {
    char line[32];
    int n = snprintf(line, sizeof line, "%lld\n", error ? (long long)error : (long long)len);
    return write_all(fd, line, (size_t)n) && (error || write_all(fd, bytes, len));
}

static bool told(int in, Talk *t, const uint8_t *facts, size_t len) {
    if (!part(in, facts, len, 0)) return false;
    for (Answer *a = t ? t->first : NULL; a; a = a->next) {
        if (!part(in, a->body.data, a->body.len, a->error)) return false;
    }
    return lseek(in, 0, SEEK_SET) == 0;
}

uint64_t bloodcast_talk_start(uint64_t talk, const uint8_t *more, size_t more_len, const uint8_t *parts, size_t len, const uint8_t *facts, size_t facts_len) {
    char *p[13];
    if (parts_of(parts, len, p, 12) < 2 || *p[0] != '/') return 0;
    size_t count = 0;
    for (size_t i = 0; i < more_len; i++) count += !more[i];
    char **folders = calloc(count + 1, sizeof *folders);
    if (!folders) abort();
    if (more_len && !parts_of(more, more_len, folders, count)) { free(folders); return 0; }
    int folder = directory(p[0]), kept = -1, in = -1;
    uint64_t run = 0;
    if (folder >= 0 && (!mkdirat(folder, "kept", 0700) || errno == EEXIST)) kept = openat(folder, "kept", DIRECTORY);
    if (kept >= 0) in = bloodcast_input(NULL, 0);
    if (in >= 0 && told(in, find(talk), facts, facts_len)) {
        p[0] = "../run";
        run = bloodcast_locked(folder, kept, in, p, folders);
    }
    if (in >= 0) close(in);
    if (kept >= 0) close(kept);
    if (folder >= 0) close(folder);
    free(folders);
    return run;
}
