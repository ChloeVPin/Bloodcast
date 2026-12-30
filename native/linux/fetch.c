// Asks the internet for one small file: the version that is out, its notes, one of their films, or the exchange rates. A process beside Bloodcast
// does it with the system's libcurl and ends, so that nothing of it stays in memory.
#include "host.h"
#include <dlfcn.h>
#include <errno.h>
#include "talk.h"
#include "../sent.h"
#include <fcntl.h>
#include <spawn.h>
#include <sys/prctl.h>
#include <sys/stat.h>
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
    Fetched reply;
    void *data;
} Fetch;

static void heard(void *data) {
    Fetch *f = data;
    char some[16384];
    ssize_t n = read(f->fd, some, sizeof some);
    if (n < 0 && errno == EINTR) return;
    if (n > 0) {
        if (f->got.len <= f->most + sizeof(int)) bloodcast_add_bytes(&f->got, some, (size_t)n);
        return;
    }
    bloodcast_unwatch(f->fd);
    close(f->fd);
    int how = 1, code = 0;
    while (waitpid(f->pid, &how, 0) < 0 && errno == EINTR) {}
    // Only a clean exit has the status after the last byte. The body itself can be empty, or binary.
    if (!how && !n && f->got.len >= sizeof code && f->got.len <= f->most + sizeof code) {
        f->got.len -= sizeof code;
        memcpy(&code, f->got.data + f->got.len, sizeof code);
        f->got.data[f->got.len] = 0;
    }
    if (code < 200 || code >= 300) free(f->got.data), f->got = (Text){};
    if (f->reply) f->reply(&f->got, code, f->data);
    else f->done(&f->got, f->data);
    free(f->got.data);
    free(f);
    bloodcast_wake_loop();
}

static void begin(char *const parts[], size_t count, size_t most, void (*done)(Text *, void *), Fetched reply, void *data) {
    Fetch *f = calloc(1, sizeof *f);
    if (!f) abort();
    Text request = {};
    bloodcast_add_bytes(&request, &most, sizeof most);
    for (size_t i = 0; i < count; i++) bloodcast_add_bytes(&request, parts[i], strlen(parts[i]) + 1);
    int in = bloodcast_input(request.data, request.len), ends[2];
    free(request.data);
    bool ok = in >= 0 && !pipe2(ends, O_CLOEXEC);
    if (ok) {
        posix_spawn_file_actions_t files;
        char *argv[] = { "bloodcast", "--fetch", reply ? count > 4 ? "sends" : "stays" : NULL, NULL };
        ok = !posix_spawn_file_actions_init(&files);
        if (ok) {
            ok = !posix_spawn_file_actions_adddup2(&files, in, 0) &&
                 !posix_spawn_file_actions_adddup2(&files, ends[1], 1) &&
                 !posix_spawn(&f->pid, "/proc/self/exe", &files, NULL, argv, environ);
            posix_spawn_file_actions_destroy(&files);
        }
        close(ends[1]);
        if (!ok) close(ends[0]);
    }
    if (in >= 0) close(in);
    if (!ok) {
        if (reply) reply(&f->got, 0, data);
        else done(&f->got, data);
        free(f);
        return;
    }
    f->fd = ends[0], f->most = most, f->done = done, f->reply = reply, f->data = data;
    bloodcast_watch(f->fd, heard, f);
}

void bloodcast_fetch_for(char *const parts[], size_t most, Fetched done, void *data) {
    begin(parts, 4, most, NULL, done, data);
}

void bloodcast_send_for(char *const parts[], size_t count, size_t most, Fetched done, void *data) {
    begin(parts, count, most, NULL, done, data);
}

void bloodcast_fetch(const char *url, const char *accept, size_t most, void (*done)(Text *, void *), void *data) {
    char *header = bloodcast_format("Accept: %s", accept);
    begin((char *[]){ (char *)url, "GET", header, "" }, 4, most, done, NULL, data);
    free(header);
}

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

// --- In the process beside it

// What of libcurl is used, under the numbers that curl.h has for it and never changes.
enum {
    WRITE_TO = 10001, URL = 10002, USER_AGENT = 10018, HEADERS = 10023, WRITE_WITH = 20011, SLOWEST = 19, SLOW_FOR = 20,
    METHOD = 10036, BODY = 10015, FOLLOW = 52, MOST_HOPS = 68, TIMEOUT = 13, CONNECT_TIMEOUT = 78, NO_SIGNAL = 99,
    PROTOCOLS = 181, HOP_PROTOCOLS = 182, HTTPS_ONLY = 2, HTTP_ONLY = 1, RESPONSE_CODE = 0x200002,
    POST = 47, READ_FROM = 10009, READ_WITH = 20012, REWIND_FOR = 10168, REWIND_WITH = 20167, SENT_SIZE = 30120,
};

static size_t pass_on(char *bytes, size_t one, size_t count, void *to) {
    size_t len = one * count;
    if (to) {
        size_t *left = to;
        if (len > *left) return 0;
        *left -= len;
    }
    for (size_t done = 0; done < len;) {
        ssize_t n = write(1, bytes + done, len - done);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return 0;
        done += (size_t)n;
    }
    return len;
}

// What libcurl calls for the next bytes to send, and to begin with them again.
static size_t send_on(char *out, size_t one, size_t count, void *sent) {
    ssize_t n = sent_read(sent, out, one * count);
    return n < 0 ? 0x10000000 : (size_t)n; // It ends the whole transfer.
}
static int send_again(void *sent, long long at, int from) {
    if (at || from != SEEK_SET) return 1;
    sent_rewind(sent);
    return 0;
}

bool bloodcast_fetched(void) {
    if (!bloodcast_started_as("--fetch")) return false;
    prctl(PR_SET_PDEATHSIG, SIGKILL);
    const char *how = bloodcast_word(2);
    bool stays = how != NULL, sends = how && !strcmp(how, "sends");
    alarm(sends ? 605 : 35);
    // Debian's has a name of its own.
    void *lib = dlopen("libcurl.so.4", RTLD_NOW) ?: dlopen("libcurl-gnutls.so.4", RTLD_NOW);
    void *(*begin)(void) = lib ? dlsym(lib, "curl_easy_init") : NULL;
    int (*set)(void *, int, ...) = lib ? dlsym(lib, "curl_easy_setopt") : NULL, (*run)(void *) = lib ? dlsym(lib, "curl_easy_perform") : NULL;
    void *(*add)(void *, const char *) = lib ? dlsym(lib, "curl_slist_append") : NULL;
    void *curl = begin && set && run && add ? begin() : NULL;
    if (!curl) _exit(1);
    size_t left;
    struct stat st;
    if (fstat(0, &st) || st.st_size < (off_t)sizeof left + 4 || read(0, &left, sizeof left) != sizeof left) _exit(1);
    size_t len = (size_t)st.st_size - sizeof left;
    char *request = malloc(len), *part[4 + 4 * MOST_PIECES];
    if (!request || read(0, request, len) != (ssize_t)len || request[len - 1]) _exit(1);
    char *rest = request;
    size_t count = 0;
    for (; rest < request + len && count < sizeof part / sizeof *part; rest += strlen(rest) + 1) part[count++] = rest;
    if (count < 4 || (!sends && count > 4)) _exit(1);
    Sent *sent = sends ? sent_open(part + 4, count - 4, part[3]) : NULL;
    if (sends && !sent) _exit(1);
    bool accept = false, kind = false, form = sends && *part[4];
    void *headers = NULL;
    char *lines = part[2];
    for (char *line; (line = strsep(&lines, "\n"));) {
        char *colon = strchr(line, ':');
        if (!colon || colon == line) continue;
        if (strchr(line, '\r') || strcspn(line, " \t") < (size_t)(colon - line)) _exit(1);
        // Leave routing and framing to curl.
        if (!strncasecmp(line, "Host:", 5) || !strncasecmp(line, "Content-Length:", 15) || !strncasecmp(line, "Transfer-Encoding:", 18)) continue;
        if (!strncasecmp(line, "Accept:", 7)) accept = true;
        if (sends && !strncasecmp(line, "Content-Type:", 13)) {
            // Only we know what stands between the parts of a form.
            if (form) continue;
            kind = true;
        }
        if (!(headers = add(headers, line))) _exit(1);
    }
    if (!accept && !(headers = add(headers, "Accept: application/json, */*"))) _exit(1);
    if (sends && !kind) {
        char line[140];
        snprintf(line, sizeof line, "Content-Type: %s", sent->type);
        if (!(headers = add(headers, line))) _exit(1);
    }
    // Else it waits for a word of the server before it sends.
    if (sends && !(headers = add(headers, "Expect:"))) _exit(1);
    // Blood lets an extension ask without encryption only on this computer and in the same network.
    bool open = stays && !strncmp(part[0], "http://", 7);
    int bad = set(curl, URL, part[0]) || set(curl, PROTOCOLS, (long)(open ? HTTP_ONLY : HTTPS_ONLY)) || set(curl, HOP_PROTOCOLS, (long)HTTPS_ONLY)
        || set(curl, HEADERS, headers) || set(curl, WRITE_WITH, pass_on) || set(curl, WRITE_TO, &left)
        || set(curl, FOLLOW, stays ? 0L : 1L);
    if (stays) bad = bad || set(curl, METHOD, part[1]) || (!sends && *part[3] && set(curl, BODY, part[3]));
    if (sends) bad = bad || set(curl, POST, 1L) || set(curl, METHOD, part[1]) || set(curl, SENT_SIZE, (long long)sent->len) || set(curl, READ_WITH, send_on)
        || set(curl, READ_FROM, sent) || set(curl, REWIND_WITH, send_again) || set(curl, REWIND_FOR, sent);
    set(curl, USER_AGENT, "Bloodcast");
    set(curl, MOST_HOPS, 5L);
    set(curl, NO_SIGNAL, 1L);
    set(curl, CONNECT_TIMEOUT, 15L);
    set(curl, SLOWEST, 1L);
    set(curl, SLOW_FOR, sends ? 60L : 15L);
    set(curl, TIMEOUT, sends ? 600L : 30L);
    bad = bad || run(curl);
    int (*tell)(void *, int, ...) = dlsym(lib, "curl_easy_getinfo");
    long code = 0;
    if (!tell || tell(curl, RESPONSE_CODE, &code)) _exit(1);
    int status = bad && code < 300 ? 0 : (int)code;
    _exit(pass_on((char *)&status, 1, sizeof status, NULL) == sizeof status ? 0 : 1);
}

#include "../market.h"

static void market_wake(void) { bloodcast_wake_loop(); }
static char *market_cache_dir(void) { return bloodcast_format("%s/bloodcast", bloodcast_cache_home()); }

static void market_got(Text *data, int status, void *job) { market_received(job, data->data, status == 200 ? data->len : 0); }

static void market_download(const char *url, size_t limit, MarketJob *job) {
    bloodcast_fetch_for((char *[]){ (char *)url, "GET", "Accept: application/octet-stream", "" }, limit, market_got, job);
}
