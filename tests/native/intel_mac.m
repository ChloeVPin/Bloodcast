// The letter shader on Intel Macs, without the line that Metal gets wrong there. Metal is made up, so this runs on any Mac.
#import <Metal/Metal.h>
#import <objc/runtime.h>
#import "../../native/mac/shared.h"
#undef __x86_64__
#define __x86_64__ 1
#include "../../native/mac/intel_mac.m"

static int failed;
static void expect(const char *what, bool ok) { printf("%s intel: %s\n", ok ? "ok  " : "FAIL", what), failed += !ok; }

@interface Library : NSObject
@property NSArray *functionNames;
@end
@implementation Library
@end

static NSString *g_source;
static Library *g_library;
static id<MTLLibrary> compiles(id d, SEL n, NSString *source, MTLCompileOptions *o, NSError **e) { (void)d, (void)n, (void)o, (void)e; g_source = source; return nil; }
static id<MTLLibrary> loads(id d, SEL n, dispatch_data_t b, NSError **e) { (void)d, (void)n, (void)b, (void)e; return (id)g_library; }
static NSString *compiled(NSString *source) { compile(nil, NULL, source, nil, NULL); return g_source; }

#define SKIPS @"if (cov <= 0.002f) discard_fragment();"
int main(void) {
    @autoreleasepool {
        g_compile = compiles, g_load = loads;
        NSString *before = @"fragment float4 rect_fs() { " SKIPS @" }\nfragment float4 glyph_fs(In in) { ", *after = @" return c; }";
        expect("only the letters lose the line", [compiled([NSString stringWithFormat:@"%@%@%@", before, SKIPS, after]) isEqualToString:[before stringByAppendingString:after]]);
        expect("another source stays", [compiled(before) isEqualToString:before] && [compiled(@"kernel") isEqualToString:@"kernel"]);
        g_library = [Library new];
        g_library.functionNames = @[@"glyph_vs", @"glyph_fs"];
        expect("Blood's own compiled shaders are passed over", !load(nil, NULL, nil, NULL));
        g_library.functionNames = @[@"other"];
        expect("those of macOS are not", load(nil, NULL, nil, NULL) == (id)g_library);
    }
    return failed != 0;
}
