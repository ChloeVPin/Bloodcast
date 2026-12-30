// Asks the internet for one small file: the version that is out, its notes, one of their films, or the exchange rates. A process beside Bloodcast
// does it with the system's libcurl and ends, so that nothing of it stays in memory.
#include "host.h"
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <signal.h>
#include <unistd.h>

extern char **environ;

// --- In Bloodcast

typedef struct {
    int fd;
    pid_t pid;
    size_t most;
    Text got;
    void (*done)(Text *, void *);
    void *data;
} Fetch;

static void heard(void *data) {
    Fetch *f = data;
    char some[16384];
    ssize_t n = read(f->fd, some, sizeof some);
    if (n < 0 && errno == EINTR) return;
    if (n > 0) {
        if (f->got.len <= f->most) bloodcast_add_bytes(&f->got, some, (size_t)n);
        return;
    }
    bloodcast_unwatch(f->fd);
    close(f->fd);
    int how = 1;
    while (waitpid(f->pid, &how, 0) < 0 && errno == EINTR) {}
    if (how || f->got.len > f->most) free(f->got.data), f->got = (Text){};
    f->done(&f->got, f->data);
    free(f->got.data);
    free(f);
    bloodcast_wake_loop();
}

// With `stays` it takes no answer from anywhere else than where it asked.
static void begin(const char *url, const char *accept, size_t most, bool stays, void (*done)(Text *, void *), void *data) {
    int ends[2];
    Fetch *f = calloc(1, sizeof *f);
    if (!f) abort();
    char *header = bloodcast_format("Accept: %s", accept);
    bool ok = pipe2(ends, O_CLOEXEC) == 0;
    if (ok) {
        posix_spawn_file_actions_t files;
        posix_spawn_file_actions_init(&files);
        posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0);
        posix_spawn_file_actions_adddup2(&files, ends[1], 1);
        char *argv[] = { "bloodcast", "--fetch", (char *)url, header, stays ? "stays" : NULL, NULL };
        ok = posix_spawn(&f->pid, "/proc/self/exe", &files, NULL, argv, environ) == 0;
        posix_spawn_file_actions_destroy(&files);
        close(ends[1]);
        if (!ok) close(ends[0]);
    }
    free(header);
    f->fd = ends[0], f->most = most, f->done = done, f->data = data;
    if (ok) bloodcast_watch(f->fd, heard, f);
    else {
        done(&f->got, data);
        free(f);
    }
}

void bloodcast_fetch(const char *url, const char *accept, size_t most, void (*done)(Text *, void *), void *data) { begin(url, accept, most, false, done, data); }

static void fetch(const uint8_t *url, size_t len, const char *accept, size_t most, void (*done)(Text *, void *)) {
    char *from = bloodcast_text_of(url, len);
    bloodcast_fetch(from, accept, most, done, NULL);
    free(from);
}

// --- What Blood asks for

static char *latest;

static void got_latest(Text *said, void *data) {
    (void)data;
    // In a text of GitHub's JSON the quotes have a backslash before them, so this is only ever the key.
    static const char key[] = "\"tag_name\":";
    const char *at = said->data ? strstr(said->data, key) : NULL;
    if (at) at += sizeof key - 1;
    while (at && *at == ' ') at++;
    const char *end = at && *at == '"' ? strchr(++at, '"') : NULL;
    free(latest);
    latest = end && end - at <= 24 ? strndup(at, (size_t)(end - at)) : strdup("");
}

// Asks `url`, GitHub's record of the latest release, for its version number. The answer comes through
// `bloodcast_latest`.
void bloodcast_ask_latest(const uint8_t *url, size_t len) {
    free(latest);
    latest = NULL;
    fetch(url, len, "application/vnd.github+json", 4 << 20, got_latest);
}

// Writes the version GitHub told, once. Returns its length, 0 when there was no usable answer, or -1 while
// there is none yet.
int64_t bloodcast_latest(uint8_t *out, size_t cap) {
    if (!latest) return -1;
    int64_t n = (int64_t)bloodcast_put_text(latest, out, cap);
    free(latest);
    latest = NULL;
    return n;
}

static Text rates;
static bool have_rates;

static void got_rates(Text *said, void *data) {
    (void)data;
    free(rates.data);
    rates = *said;
    *said = (Text){};
    have_rates = true;
}

// Asks `url` for the exchange rates. The answer comes through `bloodcast_rates`.
void bloodcast_ask_rates(const uint8_t *url, size_t len) {
    have_rates = false;
    fetch(url, len, "application/json", 65536, got_rates);
}

// Writes the file with the rates, once. Returns its length, 0 when none came, or -1 while there is none yet.
int64_t bloodcast_rates(uint8_t *out, size_t cap) {
    if (!have_rates) return -1;
    size_t n = rates.len <= cap ? rates.len : 0;
    if (n) memcpy(out, rates.data, n);
    free(rates.data);
    rates = (Text){};
    have_rates = false;
    return (int64_t)n;
}

static Text notes;
static bool have_notes;

static void got_notes(Text *said, void *data) {
    (void)data;
    free(notes.data);
    notes = *said;
    *said = (Text){};
    have_notes = true;
}

// Asks `url` for the list of releases. The answer comes through `bloodcast_log`.
void bloodcast_ask_log(const uint8_t *url, size_t len) {
    have_notes = false;
    fetch(url, len, "application/vnd.github+json", 2 << 20, got_notes);
}

// How long the answer is, 0 when none came, or -1 while there is none yet.
int64_t bloodcast_log_size(void) { return have_notes ? (int64_t)notes.len : -1; }

// Writes the answer, once.
uint64_t bloodcast_log(uint8_t *out, size_t cap) {
    size_t n = have_notes && notes.len <= cap ? notes.len : 0;
    if (n) memcpy(out, notes.data, n);
    free(notes.data);
    notes = (Text){};
    have_notes = false;
    return n;
}

// Writes the changelog that is inside the app, and returns its length.
uint64_t bloodcast_shipped_log(uint8_t *out, size_t cap) {
    static const uint8_t shipped[] = {
#embed "../../CHANGELOG.md"
    };
    if (sizeof shipped > cap) return 0;
    memcpy(out, shipped, sizeof shipped);
    return sizeof shipped;
}

// --- What an extension wants from the web

typedef struct Got {
    struct Got *next;
    uint64_t n;
    bool there, came, unwanted;
    Text text;
} Got;
static Got *gots;
static uint64_t gets;

static Got *got_of(uint64_t n) {
    Got *g = gots;
    while (g && g->n != n) g = g->next;
    return g;
}

static void forget_got(Got *g) {
    for (Got **at = &gots; *at; at = &(*at)->next) if (*at == g) { *at = g->next; break; }
    free(g->text.data);
    free(g);
}

static void got_one(Text *said, void *data) {
    Got *g = data;
    g->there = true;
    g->came = said->data != NULL;
    g->text = *said;
    *said = (Text){};
    if (g->unwanted) forget_got(g);
}

// Begins to get `url`, at most 4 MB of it and from nowhere else. Returns its number: they are counted on from one to the next.
uint64_t bloodcast_get(const uint8_t *url, size_t len) {
    Got *g = calloc(1, sizeof *g);
    if (!g) abort();
    g->n = ++gets;
    g->next = gots;
    gots = g;
    uint64_t n = g->n;
    char *from = bloodcast_text_of(url, len);
    begin(from, "application/json, */*", 4 << 20, true, got_one, g);
    free(from);
    return n;
}

// Whether all `count` from `first` on are there or will not come.
uint64_t bloodcast_got(uint64_t first, uint64_t count) {
    for (uint64_t i = 0; i < count; i++) {
        Got *g = got_of(first + i);
        if (g && !g->there) return 0;
    }
    return 1;
}

// Hands over what came, each after a line with its length, or -1, and forgets it.
Text bloodcast_gets_taken(uint64_t first, uint64_t count) {
    Text all = {};
    for (uint64_t i = 0; i < count; i++) {
        Got *g = got_of(first + i);
        char *line = bloodcast_format("%lld\n", g && g->came ? (long long)g->text.len : -1);
        bloodcast_add_bytes(&all, line, strlen(line));
        free(line);
        if (g && g->came) bloodcast_add_bytes(&all, g->text.data, g->text.len);
        // One that is under way goes when it comes.
        if (g && g->there) forget_got(g);
        else if (g) g->unwanted = true;
    }
    return all;
}

// Nobody waits for them any more.
void bloodcast_get_drop(uint64_t first, uint64_t count) { free(bloodcast_gets_taken(first, count).data); }

// --- In the process beside it

// What of libcurl is used, under the numbers that curl.h has for it and never changes.
enum {
    WRITE_TO = 10001, URL = 10002, USER_AGENT = 10018, HEADERS = 10023, WRITE_WITH = 20011, SLOWEST = 19, SLOW_FOR = 20,
    FAIL_ON_ERROR = 45, FOLLOW = 52, MOST_HOPS = 68, TIMEOUT = 13, CONNECT_TIMEOUT = 78, NO_SIGNAL = 99,
    PROTOCOLS = 181, HOP_PROTOCOLS = 182, HTTPS_ONLY = 2, RESPONSE_CODE = 0x200002,
};

static size_t pass_on(char *bytes, size_t one, size_t count, void *to) {
    (void)to;
    size_t len = one * count;
    for (size_t done = 0; done < len;) {
        ssize_t n = write(1, bytes + done, len - done);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return 0;
        done += (size_t)n;
    }
    return len;
}

bool bloodcast_fetched(void) {
    if (!bloodcast_started_as("--fetch")) return false;
    prctl(PR_SET_PDEATHSIG, SIGKILL);
    alarm(35);
    // Debian's has a name of its own.
    void *lib = dlopen("libcurl.so.4", RTLD_NOW) ?: dlopen("libcurl-gnutls.so.4", RTLD_NOW);
    void *(*begin)(void) = lib ? dlsym(lib, "curl_easy_init") : NULL;
    int (*set)(void *, int, ...) = lib ? dlsym(lib, "curl_easy_setopt") : NULL, (*run)(void *) = lib ? dlsym(lib, "curl_easy_perform") : NULL;
    void *(*add)(void *, const char *) = lib ? dlsym(lib, "curl_slist_append") : NULL;
    char *url = bloodcast_word(2), *accept = bloodcast_word(3);
    void *curl = begin && set && run && add && url && accept ? begin() : NULL;
    if (!curl) _exit(1);
    int bad = set(curl, URL, url) || set(curl, PROTOCOLS, (long)HTTPS_ONLY) || set(curl, HOP_PROTOCOLS, (long)HTTPS_ONLY);
    set(curl, USER_AGENT, "Bloodcast");
    set(curl, HEADERS, add(NULL, accept));
    set(curl, WRITE_WITH, pass_on);
    set(curl, WRITE_TO, NULL);
    set(curl, FAIL_ON_ERROR, 1L);
    bool stays = bloodcast_word(4) != NULL;
    set(curl, FOLLOW, stays ? 0L : 1L);
    set(curl, MOST_HOPS, 5L);
    set(curl, NO_SIGNAL, 1L);
    set(curl, CONNECT_TIMEOUT, 15L);
    set(curl, SLOWEST, 1L);
    set(curl, SLOW_FOR, 15L);
    set(curl, TIMEOUT, 30L);
    bad = bad || run(curl);
    int (*tell)(void *, int, ...) = dlsym(lib, "curl_easy_getinfo");
    long code = 0;
    // A page that leads elsewhere is no answer.
    if (stays && (!tell || tell(curl, RESPONSE_CODE, &code) || code != 200)) bad = 1;
    _exit(bad ? 1 : 0);
}

#include "../market.h"

static void market_wake(void) { bloodcast_wake_loop(); }
static char *market_cache_dir(void) { return bloodcast_format("%s/bloodcast", bloodcast_cache_home()); }

static void market_got(Text *data, void *job) { market_received(job, data->data, data->len); }

static void market_download(const char *url, size_t limit, MarketJob *job) {
    begin(url, "application/octet-stream", limit, true, market_got, job);
}
