// How the words of each plain text begin, kept between two searches as bits that no word can be read from. A text whose bits lack
// those of a word can't have it and is not opened. Needs names.inc.

#define MARKS_MOST (1 << 14)
// Each beginning sets as many bits.
#define BITS_EACH 3
#define BEGINNINGS 6
// A disk may note the time of a change no finer, so what changed just now could do so again unseen.
#define SETTLED_SECONDS 3

// `form` goes up when the same text would get other marks. `left_out` stands for the folders that are left out.
typedef struct { char form[8]; uint64_t left_out; } MarksHead;
// In the file `len` bytes of marks follow each, none for what is no text.
typedef struct { uint64_t key; uint32_t len; } __attribute__((packed)) Mark;
// `slots` has where each is in `map`, and 0 where there is none.
typedef struct { char *map; size_t size, count, room; uint32_t *slots; } Marks;
typedef struct { char *data; size_t len, cap; } Added;
typedef struct { uint64_t all[16 * BEGINNINGS]; int count; } Beginnings;

static const char marks_form[8] = "marks 2";

static uint64_t hash_on(uint64_t h, const char *text) {
    for (const uint8_t *c = (const uint8_t *)text; *c; c++) h = (h ^ *c) * 1099511628211ull;
    return h;
}

static uint64_t hash_of(const char *text) { return hash_on(14695981039346656037ull, text); }

static uint64_t mixed(uint64_t h) {
    h = (h ^ h >> 32) * 0xD6E8FEB86659FD93ull;
    return h ^ h >> 32;
}

static uint32_t change_stamp(struct timespec changed) { return (uint32_t)mixed((uint64_t)changed.tv_sec * 1000000000ull + (uint64_t)changed.tv_nsec); }

// `path` is the hash of one.
static uint64_t mark_key(uint64_t path, uint32_t stamp) { return mixed(path ^ (uint64_t)stamp << 16); }

// The beginnings of the folded word at `at`, from two letters on, or from one that is not in ASCII. Where words have no spaces each letter begins one, so there they are short.
static int beginnings_at(const char *at, uint64_t out[BEGINNINGS]) {
    bool ascii = (uint8_t)*at < 0x80;
    int n = 0, most = !ascii && is_unspaced(letter_at(at)) ? 3 : BEGINNINGS;
    uint64_t h = 14695981039346656037ull;
    for (int i = 0; i < most && *at && *at != ' ' && *at != '\t' && *at != '\n'; i++) {
        do h = (h ^ (uint8_t)*at++) * 1099511628211ull; while (((uint8_t)*at & 0xC0) == 0x80);
        if (i || !ascii) out[n++] = mixed(h);
    }
    return n;
}

static size_t bit_of(uint64_t beginning, int which, size_t len) { return beginning >> (which * 20) & (len * 8 - 1); }

static Beginnings beginnings_of(const Words *w) {
    Beginnings b = {};
    for (int i = 0; i < w->count; i++) b.count += beginnings_at(w->words[i], b.all + b.count);
    return b;
}

static size_t count_bits(const uint64_t *of, size_t len) {
    size_t n = 0;
    for (size_t i = 0; i < len / 8; i++) n += (size_t)__builtin_popcountll(of[i]);
    return n;
}

// Puts the marks of a folded text into `bits`, and returns how many bytes they take: the fewest that leave about half of them empty.
static uint32_t marks_of(const char *folded, uint64_t bits[MARKS_MOST / 8]) {
    memset(bits, 0, MARKS_MOST);
    for (const char *c = folded; *c; c++) {
        uint64_t all[BEGINNINGS];
        if (((uint8_t)*c & 0xC0) == 0x80 || !starts_word(folded, c)) continue;
        for (int n = beginnings_at(c, all); n--;) for (int i = 0; i < BITS_EACH; i++) {
            size_t bit = bit_of(all[n], i, MARKS_MOST);
            bits[bit / 64] |= 1ull << bit % 64;
        }
    }
    size_t len = MARKS_MOST;
    while (len > 8) {
        uint64_t half[MARKS_MOST / 16];
        for (size_t i = 0; i < len / 16; i++) half[i] = bits[i] | bits[i + len / 16];
        if (count_bits(half, len / 2) > len * 2) break;
        len /= 2;
        memcpy(bits, half, len);
    }
    return (uint32_t)len;
}

static void add_bytes(Added *a, const void *data, size_t len) {
    if (a->len + len > a->cap) {
        a->cap = (a->len + len) * 2;
        a->data = realloc(a->data, a->cap);
        if (!a->data) abort();
    }
    if (len) memcpy(a->data + a->len, data, len);
    a->len += len;
}

static void add_mark(Added *a, uint64_t key, const void *bits, uint32_t len) {
    add_bytes(a, &(Mark){ key, len }, sizeof(Mark));
    add_bytes(a, bits, len);
}

// --- In the file

static void close_marks(Marks *m) {
    if (m->map) munmap(m->map, m->size);
    if (m->slots) munmap(m->slots, m->room * sizeof *m->slots);
    *m = (Marks){};
}

// Where the one with `key` is or would be.
static uint32_t *slot_for(const Marks *m, uint64_t key) {
    size_t at = key & (m->room - 1);
    for (Mark one; m->slots[at]; at = (at + 1) & (m->room - 1)) {
        memcpy(&one, m->map + m->slots[at], sizeof one);
        if (one.key == key) break;
    }
    return &m->slots[at];
}

static Marks open_marks(const char *file) {
    Marks m = {};
    struct stat st;
    int fd = open(file, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd >= 0 && fstat(fd, &st) == 0 && st.st_size >= (off_t)sizeof(MarksHead) && st.st_size < UINT32_MAX) {
        char *map = mmap(NULL, (size_t)st.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
        if (map != MAP_FAILED) m.map = map, m.size = (size_t)st.st_size;
    }
    if (fd >= 0) close(fd);
    if (!m.map || memcmp(m.map, marks_form, sizeof marks_form)) return close_marks(&m), m;
    for (int pass = 0; pass < 2; pass++) {
        for (size_t at = sizeof(MarksHead), next; at < m.size; at = next) {
            Mark one;
            if (m.size - at < sizeof one) return close_marks(&m), m;
            memcpy(&one, m.map + at, sizeof one);
            next = at + sizeof one + one.len;
            // No key is 0, but what a disk never wrote is.
            if (!one.key || one.len > MARKS_MOST || one.len & (one.len - 1) || (one.len && one.len < 8) || next > m.size) return close_marks(&m), m;
            if (pass) *slot_for(&m, one.key) = (uint32_t)at;
            else m.count++;
        }
        if (pass) break;
        for (m.room = 64; m.room < m.count * 2;) m.room *= 2;
        // Megabytes that malloc would hold on to.
        m.slots = mmap(NULL, m.room * sizeof *m.slots, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
        if (m.slots == MAP_FAILED) abort();
    }
    return m;
}

typedef enum { NOT_READ, LACKS_IT, MAY_SAY } Marked;

// What is known of the text with `key`.
static Marked marked(const Marks *m, uint64_t key, const Beginnings *b) {
    uint32_t at = m->room ? *slot_for(m, key) : 0;
    Mark one;
    if (!at) return NOT_READ;
    memcpy(&one, m->map + at, sizeof one);
    if (!one.len) return LACKS_IT;
    const uint8_t *bits = (const uint8_t *)m->map + at + sizeof one;
    for (int n = b->count; n--;) for (int i = 0; i < BITS_EACH; i++) {
        size_t bit = bit_of(b->all[n], i, one.len);
        if (!(bits[bit / 8] >> bit % 8 & 1)) return LACKS_IT;
    }
    return MAY_SAY;
}

// Keeps `a` behind the others in `file`, which `open_marks` has read or found unfit.
static void keep_marks(const char *file, uint64_t left_out, Added *a) {
    int fd = a->len ? open(file, O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW | O_CLOEXEC, 0600) : -1;
    struct stat before;
    if (fd >= 0) {
        while (flock(fd, LOCK_EX) && errno == EINTR) {}
        MarksHead head = { .left_out = left_out };
        memcpy(head.form, marks_form, sizeof head.form);
        // Half of one would spoil all that come after it.
        if (fstat(fd, &before) == 0 && !((before.st_size || write_whole(fd, (char *)&head, sizeof head)) && write_whole(fd, a->data, a->len)) && ftruncate(fd, before.st_size)) unlink(file);
        close(fd);
    }
    a->len = 0;
}

// Whether `m` has much of files that are gone or changed, or was made when other folders were left out.
static bool is_outworn(const Marks *m, size_t files, uint64_t left_out) {
    MarksHead head;
    if (!m->map) return true;
    memcpy(&head, m->map, sizeof head);
    return head.left_out != left_out || m->count > files + files / 4 + 1000;
}

// Writes `file` anew with only those of `m` that are in `keys`.
static void renew_marks(const char *file, uint64_t left_out, Marks *m, const uint64_t *keys, size_t count) {
    char fresh[4200];
    snprintf(fresh, sizeof fresh, "%s.new", file);
    unlink(fresh);
    Added a = {};
    for (size_t i = 0; i < count && m->room; i++) {
        uint32_t at = *slot_for(m, keys[i]);
        Mark one;
        if (!at) continue;
        memcpy(&one, m->map + at, sizeof one);
        add_bytes(&a, m->map + at, sizeof one + one.len);
        if (a.len > 1 << 20) keep_marks(fresh, left_out, &a);
    }
    keep_marks(fresh, left_out, &a);
    free(a.data);
    close_marks(m);
    if (rename(fresh, file)) unlink(fresh), unlink(file);
    *m = open_marks(file);
}
