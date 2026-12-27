// Copies many small bitmaps into one texture, as a letter atlas is filled, reads it back and counts wrong pixels.
#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
enum { SIZE = 1024, N = 400, READ = 1024 };
typedef struct { uint32_t x, y, w, h, off, row; } Cell;
static uint8_t ink(uint32_t i, uint32_t x, uint32_t y) { return (uint8_t)(1u + (i * 31u + x * 7u + y * 13u) % 255u); }
static void run(id<MTLDevice> d, id<MTLCommandQueue> q, const char *name, uint32_t align, uint32_t gap, int per_encoder, int direct) {
    MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm width:SIZE height:SIZE mipmapped:NO];
    t.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    t.storageMode = direct ? (d.hasUnifiedMemory ? MTLStorageModeShared : MTLStorageModeManaged) : MTLStorageModePrivate;
    id<MTLTexture> tex = [d newTextureWithDescriptor:t];
    id<MTLBuffer> stage = [d newBufferWithLength:4 << 20 options:MTLResourceStorageModeShared];
    id<MTLBuffer> back = [d newBufferWithLength:SIZE * READ options:MTLResourceStorageModeShared];
    uint8_t *want = calloc(SIZE, SIZE), *s = stage.contents;
    static Cell c[N]; uint32_t x = 1, y = 1, sh = 0, used = 0;
    for (uint32_t i = 0; i < N; i++) {
        uint32_t w = 1 + (i * 7) % 17, h = 3 + (i * 5) % 16, row = (w + align - 1) / align * align;
        if (x + w + gap >= 256) { x = 1; y += sh + gap; sh = 0; }
        used = (used + 3) & ~3u; if (align > 4) used = (used + align - 1) / align * align;
        c[i] = (Cell){ x, y, w, h, used, row };
        for (uint32_t r = 0; r < h; r++) for (uint32_t k = 0; k < w; k++) { s[used + r * row + k] = ink(i, k, r); want[(y + r) * SIZE + x + k] = ink(i, k, r); }
        used += row * h; x += w + gap; if (h > sh) sh = h;
    }
    id<MTLCommandBuffer> cb = [q commandBuffer];
    MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
    p.colorAttachments[0].texture = tex; p.colorAttachments[0].loadAction = MTLLoadActionClear; p.colorAttachments[0].storeAction = MTLStoreActionStore;
    [[cb renderCommandEncoderWithDescriptor:p] endEncoding];
    if (direct) {
        [cb commit]; [cb waitUntilCompleted]; cb = [q commandBuffer];
        for (uint32_t i = 0; i < N; i++) [tex replaceRegion:MTLRegionMake2D(c[i].x, c[i].y, c[i].w, c[i].h) mipmapLevel:0 withBytes:s + c[i].off bytesPerRow:c[i].row];
    } else {
        id<MTLBlitCommandEncoder> b = per_encoder ? nil : [cb blitCommandEncoder];
        for (uint32_t i = 0; i < N; i++) {
            if (per_encoder) b = [cb blitCommandEncoder];
            [b copyFromBuffer:stage sourceOffset:c[i].off sourceBytesPerRow:c[i].row sourceBytesPerImage:c[i].row * c[i].h sourceSize:MTLSizeMake(c[i].w, c[i].h, 1)
                    toTexture:tex destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(c[i].x, c[i].y, 0)];
            if (per_encoder) [b endEncoding];
        }
        if (!per_encoder) [b endEncoding];
    }
    id<MTLBlitCommandEncoder> r = [cb blitCommandEncoder];
    [r copyFromTexture:tex sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(SIZE, SIZE, 1) toBuffer:back destinationOffset:0 destinationBytesPerRow:READ destinationBytesPerImage:SIZE * READ];
    [r endEncoding]; [cb commit]; [cb waitUntilCompleted];
    const uint8_t *g = back.contents; uint32_t bad = 0, cells = 0, zero = 0, first = 0, gutter = 0, by_mod[4] = {0};
    for (uint32_t i = 0; i < N; i++) { uint32_t n = 0;
        for (uint32_t yy = 0; yy < c[i].h; yy++) for (uint32_t k = 0; k < c[i].w; k++) { uint32_t at = (c[i].y + yy) * SIZE + c[i].x + k;
            if (g[at] != want[at]) { n++; zero += g[at] == 0; first += k < 3; } }
        bad += n; cells += n > 0; if (n) by_mod[c[i].w % 4]++; }
    for (uint32_t i = 0; i < SIZE * SIZE; i++) gutter += want[i] == 0 && g[i] != 0;
    printf("%-34s wrong pixels %5u in %3u of %u letters; read as 0: %u; in the first 3 columns: %u; outside letters: %u; by width mod 4: %u %u %u %u; status %lu\n",
           name, bad, cells, N, zero, first, gutter, by_mod[0], by_mod[1], by_mod[2], by_mod[3], (unsigned long)cb.status);
    free(want);
}
int main(void) { @autoreleasepool {
    for (id<MTLDevice> d in MTLCopyAllDevices()) printf("device: %s, unified %d, low power %d, headless %d, removable %d, mac2 %d, metal3 %d\n", d.name.UTF8String, d.hasUnifiedMemory, d.isLowPower, d.isHeadless, d.isRemovable, [d supportsFamily:MTLGPUFamilyMac2], [d supportsFamily:MTLGPUFamilyMetal3]);
    id<MTLDevice> d = MTLCreateSystemDefaultDevice(); if (!d) { puts("no default device"); return 0; }
    printf("default: %s\n", d.name.UTF8String); fflush(stdout);
    id<MTLCommandQueue> q = [d newCommandQueue];
    run(d, q, "as Blood does it", 1, 1, 0, 0);
    run(d, q, "rows of 4 bytes", 4, 1, 0, 0);
    run(d, q, "rows of 256 bytes", 256, 1, 0, 0);
    run(d, q, "4 pixels apart", 1, 4, 0, 0);
    run(d, q, "one encoder per letter", 1, 1, 1, 0);
    run(d, q, "written by the processor", 1, 1, 0, 1);
} }
