// Draws letters with Blood's own letter shader, in several versions, and counts pixels that are not what its formula gives.
#import <Metal/Metal.h>
#import <CoreText/CoreText.h>
#import <AppKit/AppKit.h>
typedef struct { float pos[2]; _Float16 color[4]; _Float16 size[2], uv[2], uvs[2]; uint32_t clip; } Inst;
enum { A = 2048, TW = 760, TH = 500 };
static double enc(double l) { return l <= 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055; }
static double dec(double c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); }
static double cov_of(double a, double ink, double bg) { double b = dec(bg), d = ink - b; if (fabs(d) < 0.02) return a; double t = (dec(bg + (enc(ink) - bg) * a) - b) / d; return t < 0 ? 0 : t > 1 ? 1 : t; }
int main(void) { @autoreleasepool {
    id<MTLDevice> d = MTLCreateSystemDefaultDevice(); if (!d) return 0; id<MTLCommandQueue> q = [d newCommandQueue]; NSError *e = nil;
    printf("%s\n", d.name.UTF8String);
    static uint8_t atlas[A * A]; static float want[TW * TH]; static uint8_t letter[TW * TH]; NSMutableData *insts = [NSMutableData data]; int n = 0;
    double back = dec(0.16); for (int i = 0; i < TW * TH; i++) want[i] = back;
    NSString *text = @"CalendarNotesSearch, calculate, or convert…SuggestionsViewsActionsAdd to FavoritesK"; CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    int sx = 1, sy = 1, sh = 0, tx = 2, ty = 2;
    for (int s = 0; s < 4; s++) for (int w = 0; w < 2; w++) for (NSUInteger i = 0; i < text.length; i++) { double sizes[] = { 11, 13, 15, 20 };
        CTFontRef f = (__bridge CTFontRef)[NSFont systemFontOfSize:sizes[s] weight:w ? NSFontWeightMedium : NSFontWeightRegular]; unichar u = [text characterAtIndex:i]; CGGlyph g; if (u == ' ' || !CTFontGetGlyphsForCharacters(f, &u, &g, 1)) continue;
        uint8_t px[32 * 32] = {0}; CGContextRef c = CGBitmapContextCreate(px, 32, 32, 8, 32, gray, (CGBitmapInfo)kCGImageAlphaNone); CGContextSetAllowsFontSmoothing(c, false); CGContextSetShouldSubpixelPositionFonts(c, true); CGContextSetAllowsFontSubpixelPositioning(c, true); CGContextSetGrayFillColor(c, 1, 1); CGPoint p = CGPointMake(4 + (i % 4) * 0.25, 10); CTFontDrawGlyphs(f, &g, &p, 1, c); CGContextRelease(c);
        int t = 32, b = 0, l = 32, r = 0; for (int y = 0; y < 32; y++) for (int x = 0; x < 32; x++) if (px[y * 32 + x]) { t = MIN(t, y); b = MAX(b, y + 1); l = MIN(l, x); r = MAX(r, x + 1); } if (b <= t) continue; int gw = r - l, gh = b - t;
        if (sx + gw + 1 >= A) { sx = 1; sy += sh + 1; sh = 0; } if (tx + gw + 2 >= TW) { tx = 2; ty += 26; } if (ty + 26 >= TH) break;
        double ink = n % 3 == 0 ? 1.0 : n % 3 == 1 ? 0.35 : 0.12; int pol = n % 4 < 2 ? 2 : 0;
        Inst in = { { tx, ty }, { ink, ink, ink, 1 }, { gw, gh }, { (float)sx / A, (float)sy / A }, { (float)gw / A, (float)gh / A }, ((uint32_t)pol << 30) | (n % 2 ? 0xFFFF : 0) }; [insts appendBytes:&in length:sizeof in]; n++;
        for (int y = 0; y < gh; y++) for (int x = 0; x < gw; x++) { uint8_t v = px[(t + y) * 32 + l + x]; atlas[(sy + y) * A + sx + x] = v; double a = v / 255.0, k = cov_of(a, ink, 0.06); if (pol == 0) { double m = (enc(ink) - 0.35) / 0.3; m = m < 0 ? 0 : m > 1 ? 1 : m; m = m * m * (3 - 2 * m); k = cov_of(a, ink, 0.94) * (1 - m) + k * m; } if (a <= 0.002 || k <= 0.002) k = 0; want[(ty + y) * TW + tx + x] = ink * k + back * (1 - k); letter[(ty + y) * TW + tx + x] = 1; }
        sx += gw + 1; sh = MAX(sh, gh); tx += gw + 2; }
    NSString *src = [[NSString stringWithContentsOfFile:@"ui_types.metal.inc" encoding:NSUTF8StringEncoding error:nil] stringByAppendingString:[NSString stringWithContentsOfFile:@"shaders.metal.inc" encoding:NSUTF8StringEncoding error:nil]];
    NSRange at = [src rangeOfString:@"fragment float4 glyph_fs("], end = [src rangeOfString:@"fragment float4 color_glyph_fs("]; at.length = end.location - at.location;
    NSArray *cases = @[ @[@"as Blood ships it", @""], @[@"compiled here, exact math", @""], @[@"compiled here, fast math", @""],
        @[@"read, not sampled", @"float cov = atlas.sample(s, in.uv).r;", @"float cov = atlas.read(uint2(in.uv * float2(atlas.get_width(), atlas.get_height()))).r;"],
        @[@"without the code for moving text", @"if (in.frac.x > 0.0f || in.frac.y > 0.0f) {", @"if (false) {"],
        @[@"without dropping empty pixels", @"if (cov <= 0.002f) discard_fragment();", @""],
        @[@"no dropping at all", @"discard_fragment();", @"return float4(0.0f);"],
        @[@"place from cell", @"float cov = atlas.sample(s, in.uv).r;", @"float cov = atlas.sample(s, (floor(in.uv * 2048.0f) + 0.5f) / 2048.0f).r;"] ];
    for (NSUInteger v = 0; v < cases.count; v++) { NSArray *k = cases[v]; id<MTLLibrary> lib;
        if (v == 0) { NSData *m = [NSData dataWithContentsOfFile:@"shaders.metallib"]; lib = [d newLibraryWithData:dispatch_data_create(m.bytes, m.length, NULL, DISPATCH_DATA_DESTRUCTOR_DEFAULT) error:&e]; }
        else { MTLCompileOptions *o = [MTLCompileOptions new]; o.mathMode = v == 2 ? MTLMathModeFast : MTLMathModeSafe; NSString *t = src; if (k.count > 2) { NSString *body = [src substringWithRange:at], *now = [body stringByReplacingOccurrencesOfString:k[1] withString:k[2]]; if ([now isEqual:body]) puts("NOT CHANGED"); t = [src stringByReplacingCharactersInRange:at withString:now]; } lib = [d newLibraryWithSource:t options:o error:&e]; }
        if (!lib) { printf("%s: no library: %s\n", [k[0] UTF8String], e.localizedDescription.UTF8String); continue; }
        MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new]; pd.vertexFunction = [lib newFunctionWithName:@"glyph_vs"]; pd.fragmentFunction = [lib newFunctionWithName:@"glyph_fs"]; MTLRenderPipelineColorAttachmentDescriptor *c = pd.colorAttachments[0]; c.pixelFormat = MTLPixelFormatBGRA8Unorm_sRGB; c.blendingEnabled = YES; c.sourceRGBBlendFactor = c.sourceAlphaBlendFactor = MTLBlendFactorOne; c.destinationRGBBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        id<MTLRenderPipelineState> ps = [d newRenderPipelineStateWithDescriptor:pd error:&e]; if (!ps) { printf("%s: no pipeline: %s\n", [k[0] UTF8String], e.localizedDescription.UTF8String); continue; }
        MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm width:A height:A mipmapped:NO]; td.storageMode = MTLStorageModePrivate; td.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget; id<MTLTexture> at = [d newTextureWithDescriptor:td];
        td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm_sRGB width:TW height:TH mipmapped:NO]; td.storageMode = MTLStorageModePrivate; td.usage = MTLTextureUsageRenderTarget; id<MTLTexture> out = [d newTextureWithDescriptor:td];
        id<MTLBuffer> up = [d newBufferWithBytes:atlas length:A * A options:0], ib = [d newBufferWithBytes:insts.bytes length:insts.length options:0], bk = [d newBufferWithLength:TW * 4 * TH options:0]; float clip[8] = { 0, 0, TW, TH, 0, 0, 0, 0 }; id<MTLBuffer> cl = [d newBufferWithBytes:clip length:sizeof clip options:0];
        id<MTLCommandBuffer> cb = [q commandBuffer]; id<MTLBlitCommandEncoder> bl = [cb blitCommandEncoder]; [bl copyFromBuffer:up sourceOffset:0 sourceBytesPerRow:A sourceBytesPerImage:A * A sourceSize:MTLSizeMake(A, A, 1) toTexture:at destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)]; [bl endEncoding];
        MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor]; rp.colorAttachments[0].texture = out; rp.colorAttachments[0].loadAction = MTLLoadActionClear; rp.colorAttachments[0].storeAction = MTLStoreActionStore; rp.colorAttachments[0].clearColor = MTLClearColorMake(back, back, back, 1);
        struct { float vp[2], scale; uint32_t ix; } un = { { TW, TH }, 1, 0 }; float px[2] = { TW, TH }; id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:rp]; [r setRenderPipelineState:ps]; [r setVertexBuffer:ib offset:0 atIndex:0]; [r setVertexBytes:&un length:16 atIndex:1]; [r setFragmentBytes:&un length:16 atIndex:1]; [r setFragmentBuffer:cl offset:0 atIndex:2]; [r setFragmentBytes:px length:8 atIndex:4]; [r setFragmentTexture:at atIndex:0]; [r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 instanceCount:n]; [r endEncoding];
        bl = [cb blitCommandEncoder]; [bl copyFromTexture:out sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(TW, TH, 1) toBuffer:bk destinationOffset:0 destinationBytesPerRow:TW * 4 destinationBytesPerImage:TW * 4 * TH]; [bl endEncoding]; [cb commit]; [cb waitUntilCompleted];
        const uint8_t *g = bk.contents; int bad = 0, ink = 0, none = 0; int shown = 0; char ex[400] = ""; for (int i = 0; i < TW * TH; i++) if (letter[i]) { ink++; int w = (int)lround(enc(want[i]) * 255), h = g[i * 4]; if (abs(w - h) > 4) { bad++; if (abs(h - 41) < 2) none++; if (shown++ < 8) snprintf(ex + strlen(ex), 40, " (%d,%d) %d>%d", i % TW, i / TW, w, h); } }
        printf("%-34s letters %d, pixels %d, wrong %d, of them empty %d;%s; status %lu\n", [k[0] UTF8String], n, ink, bad, none, ex, (unsigned long)cb.status); fflush(stdout);
        FILE *o = fopen([NSString stringWithFormat:@"out/ink%lu.bin", (unsigned long)v].UTF8String, "wb"); fwrite(g, 1, TW * 4 * TH, o); fclose(o);
    } } }
