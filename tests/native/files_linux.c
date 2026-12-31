// Looks for files on Linux while one has a name that is no text, in a home folder that is given.
#include "../../native/linux/files.c"
#include <assert.h>

static char home[1024];
const char *bloodcast_home(void) { return home; }
void bloodcast_wake_loop(void) {}
time_t bloodcast_last_opened(const char *path) { (void)path; return 0; }
// Another app may have opened one of them.
void bloodcast_each_recent(void (*each)(void *, const char *path, time_t when), void *data) {
    char path[2048];
    for (int i = 0; i < 2; i++) {
        snprintf(path, sizeof path, "%s/%s", home, i ? "budget caf\xE9.txt" : "budget.txt");
        each(data, path, time(NULL));
    }
}

static void make(const char *name) {
    char path[2048];
    snprintf(path, sizeof path, "%s/%s", home, name);
    FILE *f = fopen(path, "w");
    assert(f && fputs("kiwi", f) >= 0 && fclose(f) == 0);
}

// The last answer to a request, with `query` as its last line.
static const char *answer_to(const char *kind, const char *query) {
    static char out[65536];
    char what[256];
    snprintf(what, sizeof what, "files\n%s\nhome\n0\n%s", kind, query);
    bloodcast_look_for((const uint8_t *)what, strlen(what));
    *out = 0;
    // More than one may come while the folders are gone through.
    for (int quiet = 0; quiet < (*out ? 50 : 1000); quiet++, usleep(10000)) {
        size_t n = bloodcast_found((uint8_t *)out, sizeof out - 1);
        if (n) assert(n < sizeof out), out[n] = 0, quiet = 0;
    }
    return out;
}

static int bad;
static void check(const char *what, const char *answer) {
    // Bloodcast takes an answer as text, or not at all.
    char *lines = strdup(answer);
    bool text = true;
    for (char *rest = lines, *line; (line = strsep(&rest, "\t\n"));) text &= is_name(line);
    bool found = strstr(answer, "/budget.txt\t") && strstr(answer, "/budget caf\xC3\xA9.txt\t");
    printf("%s files: %s\n", text && found ? "ok  " : "FAIL", what);
    bad |= !text || !found;
    free(lines);
}

int main(int count, char **args) {
    assert(count == 2 && snprintf(home, sizeof home, "%s", args[1]) < (int)sizeof home);
    make("budget.txt"), make("budget caf\xC3\xA9.txt"), make("budget caf\xE9.txt");
    check("a name that is no text, beside one that is looked for", answer_to("-", "budget"));
    check("the same among the latest", answer_to("-", ""));
    check("the same inside files", answer_to("w", "kiwi"));
    return bad;
}
