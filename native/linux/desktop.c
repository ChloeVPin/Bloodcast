// Desktop files, and which kinds of files their apps open.
#include "desktop.h"
#include <ctype.h>
#include <locale.h>
#include <strings.h>
#include <sys/stat.h>
#include <unistd.h>

// --- Folders

static void add_folder(char ***all, size_t *n, char *folder) {
    size_t len = strlen(folder);
    while (len > 1 && folder[len - 1] == '/') folder[--len] = 0;
    bool there = folder[0] == '/' && access(folder, X_OK) == 0;
    for (size_t i = 0; i < *n; i++) there &= strcmp((*all)[i], folder) != 0;
    char **grown = there ? realloc(*all, (*n + 2) * sizeof *grown) : NULL;
    if (!grown) {
        free(folder);
        return;
    }
    *all = grown;
    grown[(*n)++] = folder;
    grown[*n] = NULL;
}

const char *const *bloodcast_data_dirs(void) {
    static char **all;
    if (all) return (const char *const *)all;
    size_t n = 0;
    all = calloc(1, sizeof *all);
    add_folder(&all, &n, strdup(bloodcast_data_home()));
    const char *listed = getenv("XDG_DATA_DIRS");
    char *copy = strdup(listed && *listed ? listed : "/usr/local/share:/usr/share"), *rest = copy;
    for (char *one; (one = strsep(&rest, ":"));) add_folder(&all, &n, strdup(one));
    free(copy);
    // Whoever started us may not have known of these.
    add_folder(&all, &n, bloodcast_format("%s/flatpak/exports/share", bloodcast_data_home()));
    add_folder(&all, &n, strdup("/var/lib/flatpak/exports/share"));
    add_folder(&all, &n, strdup("/var/lib/snapd/desktop"));
    add_folder(&all, &n, strdup("/usr/local/share"));
    add_folder(&all, &n, strdup("/usr/share"));
    return (const char *const *)all;
}

bool bloodcast_desktop_is(const char *name) {
    const char *now = getenv("XDG_CURRENT_DESKTOP");
    size_t len = strlen(name);
    for (const char *at = now; at && *at; at = strchr(at, ':') ? strchr(at, ':') + 1 : NULL) {
        if (!strncasecmp(at, name, len) && (at[len] == ':' || !at[len])) return true;
    }
    return false;
}

// --- Entries

// How well a key's language, such as "de_AT", fits the user's: 0 not at all.
static int fits(const char *lang, size_t len) {
    static char wanted[8][24];
    static int count = -1;
    if (count < 0) {
        count = 0;
        const char *said = getenv("LANGUAGE");
        const char *locale = getenv("LC_ALL");
        if (!locale || !*locale) locale = getenv("LC_MESSAGES");
        if (!locale || !*locale) locale = getenv("LANG");
        char *all = bloodcast_format("%s:%s", said ? said : "", locale ? locale : ""), *rest = all;
        for (char *one; (one = strsep(&rest, ":")) && count < 7;) {
            one[strcspn(one, ".")] = 0;
            if (!*one || strlen(one) > 23 || !strcmp(one, "C") || !strcmp(one, "POSIX")) continue;
            strcpy(wanted[count++], one);
            size_t base = strcspn(one, "_@");
            if (one[base] && count < 8) {
                memcpy(wanted[count], one, base);
                wanted[count++][base] = 0;
            }
        }
        free(all);
    }
    for (int i = 0; i < count; i++) if (strlen(wanted[i]) == len && !strncmp(wanted[i], lang, len)) return 100 - i;
    return 0;
}

static char *plain(const char *from, size_t len) {
    char *out = malloc(len + 1), *to = out;
    for (size_t i = 0; out && i < len; i++) {
        if (from[i] != '\\' || i + 1 == len) {
            *to++ = from[i];
            continue;
        }
        char next = from[++i];
        switch (next) {
            case 's': *to++ = ' '; break;
            case 'n': *to++ = '\n'; break;
            case 't': *to++ = '\t'; break;
            case 'r': *to++ = '\r'; break;
            case '\\': *to++ = '\\'; break;
            default: *to++ = '\\', *to++ = next;
        }
    }
    if (to) *to = 0;
    return out;
}

char *bloodcast_entry(const char *text, const char *group, const char *key, bool shown) {
    size_t group_len = strlen(group), key_len = strlen(key);
    bool in = false;
    const char *best = NULL;
    size_t best_len = 0;
    int best_fit = -1;
    for (const char *line = text; line && *line;) {
        const char *end = strchrnul(line, '\n'), *next = *end ? end + 1 : end;
        if (*line == '[') {
            if (in) break;
            in = (size_t)(end - line) >= group_len + 2 && !strncmp(line + 1, group, group_len) && line[1 + group_len] == ']';
        } else if (in && !strncmp(line, key, key_len)) {
            const char *at = line + key_len, *lang = NULL;
            size_t lang_len = 0;
            if (*at == '[') {
                lang = at + 1;
                lang_len = strcspn(lang, "]\n");
                at = lang + lang_len + (lang[lang_len] == ']');
            }
            while (*at == ' ' || *at == '\t') at++;
            int fit = !lang ? 0 : shown ? fits(lang, lang_len) : 0;
            if (*at == '=' && (!lang || fit) && fit > best_fit) {
                at++;
                while (*at == ' ' || *at == '\t') at++;
                while (end > at && (end[-1] == '\r' || end[-1] == ' ')) end--;
                best = at;
                best_len = (size_t)(end - at);
                best_fit = fit;
            }
        }
        line = next;
    }
    return best ? plain(best, best_len) : NULL;
}

char *bloodcast_desktop_file(const char *id) {
    if (!id || !*id || strstr(id, "..")) return NULL;
    for (const char *const *dir = bloodcast_data_dirs(); *dir; dir++) {
        char *path = bloodcast_format("%s/applications/%s", *dir, id);
        if (access(path, R_OK) == 0) return path;
        // "kde-foo.desktop" may be foo.desktop in the folder kde.
        size_t from = strlen(*dir) + sizeof "/applications/" - 1;
        for (char *dash = strchr(path + from, '-'); dash; dash = strchr(dash + 1, '-')) {
            *dash = '/';
            if (access(path, R_OK) == 0) return path;
            *dash = '-';
        }
        free(path);
    }
    return NULL;
}

// --- Kinds of files

static char *mime_file(const char *name) {
    Text all = {};
    for (const char *const *dir = bloodcast_data_dirs(); *dir; dir++) {
        char *path = bloodcast_format("%s/mime/%s", *dir, name), *text = bloodcast_read_file(path, NULL);
        if (text) bloodcast_add(&all, text);
        free(path);
        free(text);
    }
    return all.data;
}

typedef struct { const char *glob; const char *kind; int weight; } Glob;
static Glob *globs;
static size_t glob_count;

static void read_globs(void) {
    static bool done;
    if (done) return;
    done = true;
    // Kept for good: the names stay in it.
    char *text = mime_file("globs2");
    size_t cap = 0;
    for (char *line = text; line && *line;) {
        char *end = strchrnul(line, '\n'), *next = *end ? end + 1 : end;
        *end = 0;
        char *kind = strchr(line, ':'), *glob = kind ? strchr(kind + 1, ':') : NULL;
        if (*line != '#' && glob) {
            *kind++ = 0;
            *glob++ = 0;
            glob[strcspn(glob, ":")] = 0;
            if (glob_count == cap) {
                Glob *more = realloc(globs, (cap = cap ? cap * 2 : 2048) * sizeof *more);
                if (!more) return;
                globs = more;
            }
            globs[glob_count++] = (Glob){ glob, kind, atoi(line) };
        }
        line = next;
    }
}

static const char *kind_by_name(const char *name) {
    read_globs();
    const char *best = NULL;
    size_t best_len = 0, len = strlen(name);
    int best_weight = -1;
    for (size_t i = 0; i < glob_count; i++) {
        const Glob *g = &globs[i];
        size_t want = strlen(g->glob);
        bool hit = g->glob[0] == '*' && !strpbrk(g->glob + 1, "*?[") ? len >= want - 1 && !strcasecmp(name + len - (want - 1), g->glob + 1) : !strcasecmp(g->glob, name);
        if (hit && (g->weight > best_weight || (g->weight == best_weight && want > best_len))) {
            best = g->kind;
            best_len = want;
            best_weight = g->weight;
        }
    }
    return best;
}

const char *bloodcast_kind_of(const char *path) {
    struct stat st;
    if (stat(path, &st)) return "application/octet-stream";
    if (S_ISDIR(st.st_mode)) return "inode/directory";
    const char *name = strrchr(path, '/');
    const char *kind = kind_by_name(name ? name + 1 : path);
    if (kind) return kind;
    unsigned char head[1024];
    FILE *f = S_ISREG(st.st_mode) ? fopen(path, "re") : NULL;
    size_t n = f ? fread(head, 1, sizeof head, f) : 0;
    if (f) fclose(f);
    if (n > 4 && !memcmp(head, "\177ELF", 4)) return "application/x-executable";
    if (n > 4 && !memcmp(head, "%PDF", 4)) return "application/pdf";
    if (n > 8 && !memcmp(head, "\211PNG", 4)) return "image/png";
    if (n > 3 && !memcmp(head, "\377\330\377", 3)) return "image/jpeg";
    if (n > 2 && !memcmp(head, "#!", 2)) return "application/x-shellscript";
    return !f || memchr(head, 0, n) ? "application/octet-stream" : "text/plain";
}

// The word after "`kind`<sep>" in the lines of `text`.
static bool look_up(const char *text, const char *kind, char sep, char *out, size_t cap) {
    size_t len = strlen(kind);
    for (const char *line = text; line && *line;) {
        const char *end = strchrnul(line, '\n');
        if (!strncmp(line, kind, len) && line[len] == sep) {
            snprintf(out, cap, "%.*s", (int)(end - line - (ptrdiff_t)len - 1), line + len + 1);
            return true;
        }
        line = *end ? end + 1 : end;
    }
    return false;
}

void bloodcast_kind_icons(const char *kind, char *own, char *general, size_t cap) {
    static char *icons, *generic;
    static bool read;
    if (!read) {
        read = true;
        icons = mime_file("icons");
        generic = mime_file("generic-icons");
    }
    if (!look_up(icons, kind, ':', own, cap)) {
        snprintf(own, cap, "%s", kind);
        for (char *at = own; *at; at++) if (*at == '/') *at = '-';
    }
    if (!look_up(generic, kind, ':', general, cap)) snprintf(general, cap, "%.*s-x-generic", (int)strcspn(kind, "/"), kind);
}

// --- Which apps open them

typedef struct { char **out; size_t n, most; char *not[32]; size_t not_count; } Apps;

static void add_apps(Apps *a, const char *ids) {
    char *copy = ids ? strdup(ids) : NULL, *rest = copy;
    for (char *id; (id = strsep(&rest, ";")) && a->n < a->most;) {
        bool skip = !*id;
        for (size_t i = 0; i < a->not_count; i++) skip |= !strcmp(a->not[i], id);
        char *path = skip ? NULL : bloodcast_desktop_file(id);
        for (size_t i = 0; path && i < a->n; i++) {
            if (strcmp(a->out[i], path)) continue;
            free(path);
            path = NULL;
        }
        char *text = path ? bloodcast_read_file(path, NULL) : NULL, *hidden = text ? bloodcast_entry(text, "Desktop Entry", "Hidden", false) : NULL;
        if (text && (!hidden || strcmp(hidden, "true"))) a->out[a->n++] = path;
        else free(path);
        free(text);
        free(hidden);
    }
    free(copy);
}

static void add_from(Apps *a, const char *path, const char *group, const char *kind) {
    char *text = bloodcast_read_file(path, NULL), *ids = text ? bloodcast_entry(text, group, kind, false) : NULL;
    add_apps(a, ids);
    free(ids);
    free(text);
}

static void add_kind(Apps *a, const char *kind) {
    // The lists of the desktop at hand come before those for all.
    char *lists[64];
    size_t n = 0;
    const char *now = getenv("XDG_CURRENT_DESKTOP"), *dirs = getenv("XDG_CONFIG_DIRS");
    char *folders = bloodcast_format("%s:%s", bloodcast_config_home(), dirs && *dirs ? dirs : "/etc/xdg"), *rest = folders;
    for (char *folder; (folder = strsep(&rest, ":"));) {
        char *desks = strdup(now ? now : ""), *left = desks;
        for (char *desk; (desk = strsep(&left, ":")) && n < 40;) {
            for (char *c = desk; *c; c++) *c = (char)tolower(*c);
            if (*desk) lists[n++] = bloodcast_format("%s/%s-mimeapps.list", folder, desk);
        }
        free(desks);
        if (n < 40) lists[n++] = bloodcast_format("%s/mimeapps.list", folder);
    }
    free(folders);
    for (const char *const *dir = bloodcast_data_dirs(); *dir && n < 62; dir++) {
        lists[n++] = bloodcast_format("%s/applications/mimeapps.list", *dir);
        lists[n++] = bloodcast_format("%s/applications/defaults.list", *dir);
    }
    for (size_t i = 0; i < n; i++) add_from(a, lists[i], "Default Applications", kind);
    for (size_t i = 0; i < n; i++) {
        add_from(a, lists[i], "Added Associations", kind);
        char *text = bloodcast_read_file(lists[i], NULL), *gone = text ? bloodcast_entry(text, "Removed Associations", kind, false) : NULL, *left = gone;
        for (char *id; (id = strsep(&left, ";"));) if (*id && a->not_count < 32) a->not[a->not_count++] = strdup(id);
        free(gone);
        free(text);
    }
    for (const char *const *dir = bloodcast_data_dirs(); *dir; dir++) {
        char *path = bloodcast_format("%s/applications/mimeinfo.cache", *dir);
        add_from(a, path, "MIME Cache", kind);
        free(path);
    }
    for (size_t i = 0; i < n; i++) free(lists[i]);
}

size_t bloodcast_apps_for(const char *kind, char **out, size_t most) {
    static char *parents;
    if (!parents) parents = mime_file("subclasses");
    Apps a = { out, 0, most, {}, 0 };
    char now[256], up[256];
    snprintf(now, sizeof now, "%s", kind);
    add_kind(&a, now);
    // An app for text also opens a program's source.
    for (int depth = 0; depth < 4 && look_up(parents, now, ' ', up, sizeof up); depth++) {
        add_kind(&a, up);
        memcpy(now, up, sizeof now);
    }
    if (!strncmp(kind, "text/", 5)) add_kind(&a, "text/plain");
    for (size_t i = 0; i < a.not_count; i++) free(a.not[i]);
    return a.n;
}
