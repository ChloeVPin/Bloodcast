// Our own signs, the drawings of ../icons.inc, as pixels. Part of bloodcast_mac.m.
#include "../tile.inc"

// The coverage of icon `name` at `pt` points in a side x side box, one byte per pixel. Of sixteen
// sub-pixel positions around the centre it keeps the one with the crispest edges.
static NSData *icon_coverage(NSString *name, double pt, double scale, size_t side) {
    NSImage *image = bloodcast_icon_named(name);
    if (!image) return nil;
    NSSize size = NSMakeSize(round(pt * scale), round(pt * scale));
    image.size = size;
    NSMutableData *best = nil;
    double best_score = -1.0;
    for (int step = 0; step < 16; step++) {
        NSMutableData *px = [NSMutableData dataWithLength:side * side * 4];
        CGContextRef c = bitmap(px.mutableBytes, side);
        if (!c) return nil;
        double x = floor((side - size.width) / 2.0) + (step % 4) * 0.25, y = floor((side - size.height) / 2.0) + (step / 4) * 0.25;
        draw_image(c, image, NSMakeRect(x, y, size.width, size.height));
        CGContextRelease(c);
        const uint8_t *p = px.bytes;
        double score = 0.0;
        for (size_t i = 0; i < side * side; i++) score += (double)p[i * 4 + 3] * p[i * 4 + 3];
        if (score > best_score) { best_score = score; best = px; }
    }
    NSMutableData *out = [NSMutableData dataWithLength:side * side];
    const uint8_t *p = best.bytes;
    uint8_t *q = out.mutableBytes;
    for (size_t i = 0; i < side * side; i++) q[i] = p[i * 4 + 3];
    return out;
}

// Draws sign `name` in colour `ink` into `out`, straight RGBA, and returns its side, or 0 when there is none.
static uint64_t draw_sign(NSString *name, double pt, double scale, size_t side, uint32_t ink, bool tile, uint8_t *out) {
    NSData *mask = icon_coverage(name, pt, scale, side);
    if (!mask) return 0;
    const uint8_t *m = mask.bytes;
    // Blood blends in linear light, where a half-covered pixel comes out too bright on a dark
    // panel. Bend the coverage so it lands where ordinary blending would put it. On a tile that comes later, for all of it.
    double light = (0.2126 * ((ink >> 16) & 255) + 0.7152 * ((ink >> 8) & 255) + 0.0722 * (ink & 255)) / 255.0;
    double back = 0.2, lb = to_linear(back), span = to_linear(light) - lb;
    for (size_t i = 0; i < side * side; i++) {
        double a = m[i] / 255.0;
        if (span > 0.02 && !tile) a = (to_linear(back + a * (light - back)) - lb) / span;
        out[i * 4] = (ink >> 16) & 255; out[i * 4 + 1] = (ink >> 8) & 255; out[i * 4 + 2] = ink & 255;
        out[i * 4 + 3] = (uint8_t)lround(a * 255.0);
    }
    if (tile) put_on_tile(out, side, (float)scale, is_dark_ink(ink));
    return side;
}
