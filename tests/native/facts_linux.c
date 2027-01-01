// Reads recently used files again when the folder changed within the same second.
#include "../../native/linux/facts.c"
#include <assert.h>
#include <fcntl.h>

static void count_it(void *data, const char *path, time_t when) {
    (void)path, (void)when;
    (*(int *)data)++;
}

static void lay(const char *folder, const char *name, const char *url) {
    char path[2048];
    snprintf(path, sizeof path, "%s/%s", folder, name);
    FILE *f = fopen(path, "w");
    assert(f);
    fprintf(f, "[Desktop Entry]\nURL[$e]=%s\n", url);
    assert(fclose(f) == 0);
}

static int bad;
static void tell_if(const char *what, bool ok) { printf("%s facts: %s\n", ok ? "ok  " : "FAIL", what), bad |= !ok; }

// Puts a file called `name` in `folder` into the trash at `trash`, and returns whether exactly one note there leads back to it, with the file beside it.
static bool trashes(const char *folder, const char *name, const char *trash, const char *told_from) {
    char path[2048], info[1200], text[8192];
    snprintf(path, sizeof path, "%s/%s", folder, name);
    FILE *f = fopen(path, "w");
    assert(f && fputs("text", f) >= 0 && fclose(f) == 0);
    if (!bloodcast_trash((const uint8_t *)path, strlen(path)) || !access(path, F_OK)) return false;
    snprintf(info, sizeof info, "%s/info", trash);
    DIR *all = opendir(info);
    int found = 0;
    for (struct dirent *e; all && (e = readdir(all));) {
        char *end = strstr(e->d_name, ".trashinfo"), *uri = bloodcast_uri_of(path + strlen(told_from));
        if (end) {
            snprintf(path, sizeof path, "%s/%s", info, e->d_name);
            f = fopen(path, "r");
            text[f ? fread(text, 1, sizeof text - 1, f) : 0] = 0;
            if (f) fclose(f);
            char *line = bloodcast_format("\nPath=%s\n", uri + 7);
            snprintf(path, sizeof path, "%s/files/%.*s", trash, (int)(end - e->d_name), e->d_name);
            found += strstr(text, line) && !access(path, F_OK);
            free(line);
            snprintf(path, sizeof path, "%s/%s", folder, name);
        }
        free(uri);
    }
    if (all) closedir(all);
    return found == 1;
}

static void check_trash(const char *home, const char *data) {
    char trash[1200], name[256] = "", again[300];
    snprintf(trash, sizeof trash, "%s/Trash", data);
    tell_if("a file goes into the trash", trashes(home, "a letter.txt", trash, ""));
    // The longest names that a disk takes, which leave no room for the ending of the note.
    while (strlen(name) + 7 < sizeof name) strcat(name, "\u65E5");
    strcat(name, ".mp4");
    tell_if("one with the longest name too", trashes(home, name, trash, ""));
    memset(name, 'a', 255), name[255] = 0;
    tell_if("and one without an ending", trashes(home, name, trash, ""));
    name[9] = '.';
    tell_if("and one that is nearly all ending", trashes(home, name, trash, ""));
    snprintf(again, sizeof again, "%s/files/a letter.2.txt", trash);
    snprintf(name, sizeof name, "%s/a letter.txt", home);
    FILE *f = fopen(name, "w");
    assert(f && !fclose(f));
    tell_if("a second one of the same name gets a number", bloodcast_trash((const uint8_t *)name, strlen(name)) && !access(again, F_OK));
}

int main(int count, char **args) {
    assert(count == 2);
    char data[1024], home[1024], folder[1200], recent[1400];
    snprintf(home, sizeof home, "%s/home", args[1]);
    snprintf(data, sizeof data, "%s/new/data", args[1]);
    snprintf(recent, sizeof recent, "%s/recently-used.xbel", data);
    assert(!mkdir(home, 0700) || errno == EEXIST);
    setenv("HOME", home, 1);
    setenv("XDG_DATA_HOME", data, 1);
    // As on a system where no app has kept anything yet.
    snprintf(folder, sizeof folder, "%s/Trash", data);
    tell_if("the trash is made with the folders above it", trashes(home, "first.txt", folder, ""));
    assert(!mkdir(data, 0700) || errno == EEXIST);
    snprintf(folder, sizeof folder, "%s/RecentDocuments", data);
    assert(!mkdir(folder, 0700) || errno == EEXIST);
    (void)recent;
    lay(folder, "one.desktop", "file:///home/one.txt");
    struct timespec first = { .tv_sec = 1000000, .tv_nsec = 100 };
    assert(!utimensat(AT_FDCWD, folder, (struct timespec[]){ first, first }, 0));
    int before = 0;
    bloodcast_each_recent(count_it, &before);
    lay(folder, "two.desktop", "file:///home/two.txt");
    struct timespec second = { .tv_sec = 1000000, .tv_nsec = 200 };
    assert(!utimensat(AT_FDCWD, folder, (struct timespec[]){ second, second }, 0));
    int after = 0;
    bloodcast_each_recent(count_it, &after);
    bool ok = before == 1 && after == 2;
    printf("%s facts: a recent folder that changed in the same second is read again\n", ok ? "ok  " : "FAIL");
    if (!ok) printf("     before %d after %d\n", before, after);
    check_trash(home, data);
    return !ok || bad;
}
