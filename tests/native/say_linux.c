// Measures lines of a very large message, including one that has a trailing blank line.
#include "../../native/linux/say.c"
#include <assert.h>

// Only the width matters here: every byte is as wide as its size makes it.
const Shaped *bloodcast_text_shape(uint32_t face, uint32_t size_16, float scale, const uint8_t *s, uint32_t len, uint32_t *count, float *width) {
    (void)face, (void)s;
    *count = 0;
    *width = (float)len * (float)size_16 / 1600.0f * scale;
    return (const Shaped *)s;
}

int main(void) {
    char text[128];
    size_t at = 0;
    for (int i = 0; i < 24; i++) text[at++] = 'a', text[at++] = '\n';
    text[at++] = '\n', text[at] = 0;
    Row rows[MOST_LINES];
    int n = rows_at(text, 280 * 16, 1.0f, LARGE_ACROSS, rows);
    bool trailing = n == 24 && rows[0].len == 1 && rows[23].len == 1;
    at = 0;
    for (int i = 0; i < 25; i++) text[at++] = 'a', text[at++] = '\n';
    text[at] = 0;
    int over = rows_at(text, 280 * 16, 1.0f, LARGE_ACROSS, rows);
    bool more = over == 0;
    printf("%s say: a very large message with a trailing blank line still has its lines\n", trailing && more ? "ok  " : "FAIL");
    if (!(trailing && more)) printf("     trailing %d, 25 lines %d\n", n, over);
    char small[301];
    memset(small, 'a', 300), small[150] = ' ', small[300] = 0;
    bool two = rows_at(small, SIZE_16, 1.0f, 30, rows) == 2 && rows[0].len == 150 && rows[1].len == 149;
    printf("%s say: a message wider than the screen's pill is parted between words\n", two ? "ok  " : "FAIL");
    return !(trailing && more && two);
}
