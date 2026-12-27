// Draws letters the way Blood's atlas does, compares each with its own outline filled as a path, then puts them
// through a texture and a shader and compares what comes back.
#import <Metal/Metal.h>
#import <CoreText/CoreText.h>
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
enum { W = 64, H = 64 };
static CGColorSpaceRef gray;
static CGContextRef make(uint8_t *b, int w, int h, int stride) { return CGBitmapContextCreate(b, w, h, 8, stride, gray, (CGBitmapInfo)kCGImageAlphaNone); }
static void draw(CGContextRef c, CTFontRef f, CGGlyph g, double sub, int sc, int mode) {
    CGContextSaveGState(c); CGContextSetAllowsAntialiasing(c, true); CGContextSetShouldAntialias(c, true); CGContextSetAllowsFontSmoothing(c, false);
    if (mode != 2) { CGContextSetShouldSubpixelPositionFonts(c, true); CGContextSetAllowsFontSubpixelPositioning(c, true); }
    if (mode == 3) { CGContextSetShouldSubpixelQuantizeFonts(c, false); CGContextSetAllowsFontSubpixelQuantization(c, false); }
    CGContextSetGrayFillColor(c, 1, 1); CGContextScaleCTM(c, sc, sc);
    CGPoint p = CGPointMake((8 + sub) / sc, 16.0 / sc);
    if (mode == 1) { CGAffineTransform t = CGAffineTransformMakeTranslation(p.x, p.y); CGPathRef o = CTFontCreatePathForGlyph(f, g, &t); if (o) { CGContextAddPath(c, o); CGContextFillPath(c); CGPathRelease(o); } }
    else CTFontDrawGlyphs(f, &g, &p, 1, c);
    CGContextRestoreGState(c);
}
static const char *SRC = "#include <metal_stdlib>\nusing namespace metal; struct V { float4 p [[position]]; float2 uv; };"
 "vertex V v(uint i [[vertex_id]]) { float2 o[6] = { {0,0},{1,0},{0,1},{1,0},{1,1},{0,1} }; V r; r.p = float4(o[i].x*2-1, 1-o[i].y*2, 0, 1); r.uv = o[i]; return r; }"
 "fragment float4 f(V in [[stage_in]], texture2d<float> t [[texture(0)]]) { constexpr sampler s(mag_filter::nearest, min_filter::nearest, address::clamp_to_edge); return float4(t.sample(s, in.uv).r); }";
int main(void) { @autoreleasepool {
    gray = CGColorSpaceCreateDeviceGray();
    NSString *text = @"CalendarNotesSearch, calculate, or convert…SuggestionsViewsActionsAdd to Favorites⌘K";
    double sizes[] = { 11, 13, 15, 17, 20 }; NSFontWeight wt[] = { NSFontWeightRegular, NSFontWeightMedium, NSFontWeightSemibold };
    FILE *raw = fopen("out/letters.bin", "wb"); int total = 0, far[4] = {0}; static uint8_t atlas[1024 * 1024]; int cell = 0, shown = 0;
    uint8_t *many = calloc(W, H); CGContextRef kept = make(many, W, H, W);
    for (int sc = 1; sc <= 2; sc++) for (int s = 0; s < 5; s++) for (int w = 0; w < 3; w++) {
        CTFontRef f = (__bridge CTFontRef)[NSFont systemFontOfSize:sizes[s] weight:wt[w]];
        for (NSUInteger i = 0; i < text.length; i++) for (int b = 0; b < 4; b++) {
            unichar u = [text characterAtIndex:i]; CGGlyph g; if (!CTFontGetGlyphsForCharacters(f, &u, &g, 1)) continue;
            static uint8_t px[4][W * H]; int worst[4] = {0};
            for (int m = 0; m < 4; m++) { memset(many, 0, W * H); draw(kept, f, g, b * 0.25, sc, m); memcpy(px[m], many, W * H); }
            for (int m = 0; m < 4; m += m ? 1 : 2) { if (m == 2 && b) continue; for (int k = 0; k < W * H; k++) { if (px[m][k] == 0 && px[1][k] > 100) worst[m]++; } if (worst[m]) far[m]++; }
            total++; fwrite(px[0], 1, W * H, raw);
            if (worst[0] && shown++ < 6) { printf("%C size %.0f weight %d bin %d scale %d, holes %d: as drawn | its outline\n", u, sizes[s], w, b, sc, worst[0]);
                for (int y = 20; y < 52; y++) { int any = 0; for (int x = 6; x < 26; x++) any |= px[0][y * W + x] | px[1][y * W + x]; if (!any) continue; for (int m = 0; m < 2; m++) { for (int x = 6; x < 26; x++) printf("%3d ", px[m][y * W + x]); printf(m ? "\n" : " | "); } } }
            if (cell < 256) { for (int y = 0; y < H; y++) memcpy(atlas + ((cell / 16) * 64 + y) * 1024 + (cell % 16) * 64, px[0] + y * W, W); cell++; }
        } }
    fclose(raw);
    printf("%d letters. With holes: as Blood draws %d, without subpixel places %d, without rounding of places %d\n", total, far[0], far[2], far[3]);
    id<MTLDevice> d = MTLCreateSystemDefaultDevice(); if (!d) return 0; id<MTLCommandQueue> q = [d newCommandQueue]; NSError *e = nil;
    id<MTLLibrary> lib = [d newLibraryWithSource:@(SRC) options:nil error:&e]; if (!lib) { puts(e.description.UTF8String); return 0; }
    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new]; pd.vertexFunction = [lib newFunctionWithName:@"v"]; pd.fragmentFunction = [lib newFunctionWithName:@"f"]; pd.colorAttachments[0].pixelFormat = MTLPixelFormatR8Unorm;
    id<MTLRenderPipelineState> ps = [d newRenderPipelineStateWithDescriptor:pd error:&e];
    for (int target = 0; target < 2; target++) {
        MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm width:1024 height:1024 mipmapped:NO]; t.storageMode = MTLStorageModePrivate; t.usage = MTLTextureUsageShaderRead | (target ? MTLTextureUsageRenderTarget : 0);
        id<MTLTexture> a = [d newTextureWithDescriptor:t]; t.usage = MTLTextureUsageRenderTarget; id<MTLTexture> o = [d newTextureWithDescriptor:t];
        id<MTLBuffer> in = [d newBufferWithBytes:atlas length:1 << 20 options:0], back = [d newBufferWithLength:1 << 20 options:0]; id<MTLCommandBuffer> cb = [q commandBuffer];
        if (target) { MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor]; p.colorAttachments[0].texture = a; p.colorAttachments[0].loadAction = MTLLoadActionClear; p.colorAttachments[0].storeAction = MTLStoreActionStore; [[cb renderCommandEncoderWithDescriptor:p] endEncoding]; }
        id<MTLBlitCommandEncoder> bl = [cb blitCommandEncoder];
        for (int y = 0; y < 1024; y += 13) for (int x = 0; x < 1024; x += 11) { int w = MIN(11, 1024 - x), h = MIN(13, 1024 - y); [bl copyFromBuffer:in sourceOffset:y * 1024 + x sourceBytesPerRow:1024 sourceBytesPerImage:1024 * h sourceSize:MTLSizeMake(w, h, 1) toTexture:a destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(x, y, 0)]; }
        [bl endEncoding]; MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor]; p.colorAttachments[0].texture = o; p.colorAttachments[0].loadAction = MTLLoadActionClear; p.colorAttachments[0].storeAction = MTLStoreActionStore;
        id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:p]; [r setRenderPipelineState:ps]; [r setFragmentTexture:a atIndex:0]; [r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6]; [r endEncoding];
        bl = [cb blitCommandEncoder]; [bl copyFromTexture:o sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(1024,1024,1) toBuffer:back destinationOffset:0 destinationBytesPerRow:1024 destinationBytesPerImage:1 << 20]; [bl endEncoding]; [cb commit]; [cb waitUntilCompleted];
        int bad = 0; const uint8_t *k = back.contents; for (int i = 0; i < 1 << 20; i++) bad += k[i] != atlas[i]; printf("through the shader, atlas %s: wrong pixels %d\n", target ? "as Blood makes it" : "only for reading", bad);
    } } }
