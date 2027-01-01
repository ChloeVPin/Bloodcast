// A picture of an extension on the clipboard. Part of clipboard.c.
// What a picture is, by how it begins.
static const char *picture_kind(const uint8_t *b, size_t len) {
    if (len < 33) return NULL;
    if (!memcmp(b, "\211PNG\r\n\032\n", 8)) return PNG;
    if (!memcmp(b, "\377\330\377", 3)) return "image/jpeg";
    if (!memcmp(b, "GIF87a", 6) || !memcmp(b, "GIF89a", 6)) return "image/gif";
    return !memcmp(b, "RIFF", 4) && !memcmp(b + 8, "WEBP", 4) ? "image/webp" : NULL;
}

// Puts a picture that an extension keeps on it: the folder that is its own, a line feed and the name in it, as `kept_picture` takes them.
// It goes as what it is, so that what moves goes on moving, and as a PNG for all apps that know nothing else. Returns 0, with nothing changed, when it is none.
uint64_t bloodcast_kept_copy(const uint8_t *name, size_t len) {
    char *path = bloodcast_text_of(name, len);
    size_t size = 0, at = 0;
    int fd = kept_picture(path, &size);
    free(path);
    uint8_t *all = fd >= 0 ? malloc(size) : NULL;
    while (all && at < size) {
        ssize_t n = read(fd, all + at, size - at);
        if (n > 0) at += (size_t)n;
        else if (n < 0 && errno == EINTR) continue;
        else break;
    }
    const char *kind = all && at == size ? picture_kind(all, size) : NULL;
    if (kind) {
        size_t png_size = 0;
        uint8_t *png = strcmp(kind, PNG) ? bloodcast_as_png(fd, &png_size) : NULL;
        drop_parts();
        add_part(kind, all, size);
        if (png) add_part(PNG, png, png_size);
        free(png);
    }
    if (fd >= 0) close(fd);
    free(all);
    return kind && own();
}
