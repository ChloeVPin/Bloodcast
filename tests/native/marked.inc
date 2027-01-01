// The marks of a text have the beginning of every word that is found in it, in all ways of writing, and few others.
static bool wrongly_marked(void) {
    static const char *const texts[] = {
        "The Walrus said “invoices” (x86_64) r&d #define a.b->c 100% \"q\" l'été", "今日は猫を見た。 PDF版", "สวัสดี ประชุม", "Счёт за ноябрь, καφές", "한국어 😀emoji Şedință Straße\ttab\nline", "a", "",
    };
    static char folded[4096];
    static uint64_t bits[MARKS_MOST / 8];
    int lost = 0, taken = 0;
    for (size_t t = 0; t < sizeof texts / sizeof *texts; t++) {
        fold(texts[t], folded, sizeof folded);
        uint32_t len = marks_of(folded, bits);
        struct { Mark mark; char bits[MARKS_MOST]; } __attribute__((packed)) one = { .mark = { 7, len } };
        memcpy(one.bits, bits, len);
        char map[sizeof(MarksHead) + sizeof one];
        memcpy(map + sizeof(MarksHead), &one, sizeof one);
        uint32_t slots[2] = { 0, sizeof(MarksHead) };
        Marks m = { map, sizeof map, 1, 2, slots };
        for (const char *from = folded; *from; from++) for (size_t n = 1; n <= 24 && from[n - 1]; n++) {
            char typed[32] = "";
            Words w;
            if (((uint8_t)*from & 0xC0) == 0x80 || ((uint8_t)from[n] & 0xC0) == 0x80) continue;
            memcpy(typed, from, n);
            split_words(&w, typed);
            Beginnings b = beginnings_of(&w);
            if (w.count && says(folded, &w) && marked(&m, 7, &b) != MAY_SAY) printf("FAIL  files: the marks of a text lack %s\n", typed), lost++;
        }
        for (int i = 0; i < 1000; i++) {
            char typed[32];
            Words w;
            snprintf(typed, sizeof typed, "%c%c%d", 'b' + i % 20, 'f' + i / 20 % 20, i);
            split_words(&w, typed);
            Beginnings b = beginnings_of(&w);
            taken += marked(&m, 7, &b) != LACKS_IT;
        }
    }
    if (taken > 700) printf("FAIL  files: the marks take %d of 7000 words that are in no text\n", taken), lost++;
    return lost;
}
