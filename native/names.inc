// Comparing the names of files with what is typed, whatever their case and accents.
#include <ctype.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

// Greek and Cyrillic letters with a mark, and the letters without it.
static uint32_t unmarked(uint32_t u) {
    static const uint16_t of[][2] = {
        {0x3AC, 0x3B1}, {0x3AD, 0x3B5}, {0x3AE, 0x3B7}, {0x3AF, 0x3B9}, {0x3CC, 0x3BF}, {0x3CD, 0x3C5}, {0x3CE, 0x3C9}, {0x386, 0x3B1}, {0x388, 0x3B5}, {0x389, 0x3B7}, {0x38A, 0x3B9}, {0x38C, 0x3BF}, {0x38E, 0x3C5}, {0x38F, 0x3C9},
        {0x390, 0x3B9}, {0x3CA, 0x3B9}, {0x3AA, 0x3B9}, {0x3B0, 0x3C5}, {0x3CB, 0x3C5}, {0x3AB, 0x3C5}, {0x3C2, 0x3C3}, {0x439, 0x438}, {0x451, 0x435}, {0x453, 0x433}, {0x457, 0x456}, {0x45C, 0x43A}, {0x45E, 0x443},
    };
    for (size_t i = 0; i < sizeof of / sizeof *of; i++) if (of[i][0] == u) return of[i][1];
    return u;
}

static size_t fold(const char *from, char *to, size_t cap) {
    // From À on. What has no letter of its own is a dot.
    static const char latin[] = "aaaaaaaceeeeiiiidnooooo.ouuuuytsaaaaaaaceeeeiiiidnooooo.ouuuuyty"
                                "aaaaaaccccccccddddeeeeeeeeeegggggggghhhhiiiiiiiiiiiijjkkklllllll"
                                "lllnnnnnnnnnoooooooorrrrrrssssssssttttttuuuuuuuuuuuuwwyyyzzzzzzs";
    // From Ḁ on, with all that Vietnamese has.
    static const char more[] = "aabbbbbbccddddddddddeeeeeeeeeeffgghhhhhhhhhhiiiikkkkkkllllllllmmmmmmnnnnnnnnoooooooopppprrrrrrrrssssssssssttttttttuuuuuuuuuuvvvv"
                               "wwwwwwwwwwxxxxyyzzzzzzhtwy......aaaaaaaaaaaaaaaaaaaaaaaaeeeeeeeeeeeeeeeeiiiioooooooooooooooooooooooouuuuuuuuuuuuuuyyyyyyyy......";
    size_t n = 0;
    for (const uint8_t *c = (const uint8_t *)from; *c && n + 4 < cap;) {
        if (*c < 0x80) {
            to[n++] = (char)(*c >= 'A' && *c <= 'Z' ? *c | 32 : *c);
            c++;
            continue;
        }
        if (*c == 0xE2 && c[1] == 0x80 && (c[2] == 0x98 || c[2] == 0x99)) { // a curly apostrophe
            to[n++] = '\'';
            c += 3;
            continue;
        }
        int len = *c >= 0xF0 ? 4 : *c >= 0xE0 ? 3 : 2;
        if (*c == 0xE1 && c[1] >= 0xB8 && c[1] < 0xBC && c[2] && more[(c[1] & 3) << 6 | (c[2] & 63)] != '.') {
            to[n++] = more[(c[1] & 3) << 6 | (c[2] & 63)];
            c += 3;
            continue;
        }
        uint32_t u = len == 2 ? (uint32_t)(*c & 31) << 6 | (c[1] & 63) : 0;
        if (len == 2 && c[1] && u >= 0x300 && u < 0x370) { // an accent of its own
            c += 2;
            continue;
        }
        if (u >= 0x218 && u <= 0x21B) { // Ș ș Ț ț
            to[n++] = u < 0x21A ? 's' : 't';
            c += 2;
            continue;
        }
        if (u == 0xDF) { // ß
            to[n++] = 's', to[n++] = 's';
            c += 2;
            continue;
        }
        if (len == 2 && c[1] && u >= 0xC0 && u < 0x180 && latin[u - 0xC0] != '.') {
            to[n++] = latin[u - 0xC0];
            c += 2;
            continue;
        }
        if ((u >= 0x391 && u <= 0x3A9) || (u >= 0x410 && u <= 0x42F)) u += 0x20;
        else if (u >= 0x400 && u < 0x410) u += 0x50;
        u = unmarked(u);
        if (len == 2 && c[1]) to[n++] = (char)(0xC0 | u >> 6), to[n++] = (char)(0x80 | (u & 63)), c += 2;
        else for (; len-- && *c; c++) to[n++] = (char)*c;
    }
    to[n] = 0;
    return n;
}

typedef struct { char all[256], text[256]; char *words[16]; size_t lens[16]; int count; size_t len; } Words;

static void split_words(Words *w, const char *query) {
    *w = (Words){};
    fold(query, w->text, sizeof w->text);
    char *rest = w->text;
    for (char *one; w->count < 16 && (one = strsep(&rest, " \t"));) {
        if (!*one) continue;
        w->words[w->count] = one;
        w->lens[w->count++] = strlen(one);
        snprintf(w->all + w->len, sizeof w->all - w->len, "%s%s", w->len ? " " : "", one);
        w->len += strlen(one) + (w->len > 0);
    }
}

static uint32_t letter_at(const char *at) {
    const uint8_t *c = (const uint8_t *)at;
    int more = *c < 0xC0 ? 0 : *c < 0xE0 ? 1 : *c < 0xF0 ? 2 : 3;
    uint32_t u = more ? *c & (0x3Fu >> more) : *c;
    while (more-- && (*++c & 0xC0) == 0x80) u = u << 6 | (*c & 63);
    return u;
}

// Chinese, Japanese and Thai have no spaces between words.
static bool is_unspaced(uint32_t u) { return (u >= 0xE00 && u < 0xF00) || (u >= 0x2E80 && u < 0xAC00) || (u >= 0xF900 && u < 0xFB00) || (u >= 0x20000 && u < 0x40000); }

static bool starts_word(const char *name, const char *at) {
    if (at == name) return true;
    if ((uint8_t)at[-1] < 0x80 && !isalnum((uint8_t)at[-1])) return true;
    if ((uint8_t)*at >= 0x80 && is_unspaced(letter_at(at))) return true;
    if ((uint8_t)at[-1] < 0x80) return false;
    const char *before = at - 1;
    while (before > name && ((uint8_t)*before & 0xC0) == 0x80) before--;
    uint32_t u = letter_at(before);
    // Quotation marks, dashes, arrows and other signs.
    return is_unspaced(u) || (u >= 0xA0 && u < 0xC0 && u != 0xAA && u != 0xB5 && u != 0xBA) || (u >= 0x2000 && u < 0x2C00);
}

static size_t letters_of(const char *text, size_t len) {
    size_t n = 0;
    for (size_t i = 0; i < len; i++) n += isalnum((uint8_t)text[i]) || (uint8_t)text[i] >= 0x80;
    return n;
}

// "folder taxes" and "taxes folder" ask for a folder, unless a name has that word itself. Whether `query` does, with `w` the rest.
static bool asks_folder(Words *w, const char *query) {
    split_words(w, query);
    int last = w->count - 1;
    if (last < 1) return false;
    bool first = !strcmp(w->words[0], "folder") || !strcmp(w->words[0], "folders");
    if (!first && strcmp(w->words[last], "folder") && strcmp(w->words[last], "folders")) return false;
    if (first) memmove(w->all, w->all + w->lens[0] + 1, w->len - w->lens[0]);
    w->len -= w->lens[first ? 0 : last] + 1;
    w->all[w->len] = 0;
    if (first) memmove(w->words, w->words + 1, (size_t)last * sizeof *w->words), memmove(w->lens, w->lens + 1, (size_t)last * sizeof *w->lens);
    w->count = last;
    return true;
}

// How well a folded name fits: whole, whole but for its signs, from its start, from the start of a word, or anywhere. Below 0 it does not.
static double fit_name(const char *name, const Words *w) {
    double sum = 0;
    size_t letters = 0;
    bool starts = true;
    for (int i = 0; i < w->count; i++) {
        const char *at = strstr(name, w->words[i]);
        if (!at) return -1;
        // One further on may start a word.
        for (const char *next = at; next && !starts_word(name, at); next = strstr(next + 1, w->words[i])) if (starts_word(name, next)) at = next;
        bool start = starts_word(name, at);
        // A letter or two is in nearly every name.
        if (!start && w->lens[i] < 3) return -1;
        sum += at == name ? 3 : start ? 2 : 1;
        letters += letters_of(w->words[i], w->lens[i]);
        starts = starts && start;
    }
    const char *dot = strrchr(name, '.');
    size_t len = strlen(name), bare = dot && dot != name ? (size_t)(dot - name) : len;
    if (starts && len >= w->len && !strncmp(name, w->all, w->len) && (w->len == bare || w->len == len)) return 7.5;
    // Whole, whatever signs stand between the words.
    if (starts && letters && (letters == letters_of(name, bare) || letters == letters_of(name, len))) return 6;
    return sum / w->count + 0.5 * fmin(1, (double)w->len / (double)(bare ? bare : 1));
}
