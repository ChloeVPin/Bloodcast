// add-color IN.car OUT.car NAME RRGGBB: adds a named color to a compiled asset catalog, and leaves all else in it as it is.
// Apple's own tool for that comes only with Xcode. This one uses the framework that macOS reads these files with.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>

typedef struct { uint16_t what, is; } Part;
@interface NSObject (CoreUI)
- (id)initWithPath:(NSString *)path forWriting:(BOOL)writes;
- (NSArray *)allAssetKeys;
- (NSArray<NSString *> *)allRenditionNames;
- (NSData *)keyFormatData;
- (id)initWithColorNamed:(NSString *)name colorSpaceID:(NSUInteger)space components:(NSArray<NSNumber *> *)c;
- (NSData *)CSIRepresentationWithCompression:(BOOL)small;
- (BOOL)setAsset:(NSData *)data forKey:(NSData *)key;
- (void)setRenditionKey:(const Part *)key hotSpot:(CGPoint)at forName:(const char *)name;
- (void)setRenditionCount:(unsigned)n;
- (BOOL)updateBitmapInfo;
- (BOOL)writeToDiskAndCompact:(BOOL)small;
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 5) return fprintf(stderr, "usage: add-color IN.car OUT.car NAME RRGGBB\n"), 2;
        NSString *in = @(argv[1]), *out = @(argv[2]);
        NSFileManager *files = NSFileManager.defaultManager;
        [files removeItemAtPath:out error:nil];
        if (![files copyItemAtPath:in toPath:out error:nil]) return fprintf(stderr, "add-color: can't write %s\n", argv[2]), 1;
        dlopen("/System/Library/PrivateFrameworks/CoreUI.framework/CoreUI", RTLD_NOW);
        id car = [[NSClassFromString(@"CUIMutableCommonAssetStorage") alloc] initWithPath:out forWriting:YES];
        const unsigned rgb = (unsigned)strtoul(argv[4], NULL, 16);
        id color = [[NSClassFromString(@"CSIGenerator") alloc] initWithColorNamed:@(argv[3]) colorSpaceID:1 components:@[@((rgb >> 16) / 255.0), @((rgb >> 8 & 255) / 255.0), @((rgb & 255) / 255.0), @1.0]];
        // A color of any look: its element, its part, a number that nothing else in there has, and scale 1.
        const Part name[] = { { 1, 85 }, { 2, 217 }, { 17, 0x0B1D }, { 0, 0 } }, scale = { 12, 1 };
        const uint32_t *format = [[car keyFormatData] bytes];
        if (!format || !color) return fprintf(stderr, "add-color: this macOS does it another way\n"), 1;
        NSMutableData *key = [NSMutableData dataWithLength:format[2] * 2];
        for (uint32_t i = 0; i < format[2]; i++) {
            uint16_t *to = (uint16_t *)key.mutableBytes + i;
            for (const Part *p = name; p->what; p++) if (p->what == format[3 + i]) *to = p->is;
            if (format[3 + i] == scale.what) *to = scale.is;
        }
        BOOL ok = [car setAsset:[color CSIRepresentationWithCompression:NO] forKey:key];
        [car setRenditionKey:name hotSpot:CGPointMake(0, 0) forName:argv[3]];
        [car setRenditionCount:(unsigned)[car allAssetKeys].count];
        ok = ok && [car updateBitmapInfo] && [car writeToDiskAndCompact:YES];
        return ok ? 0 : (fprintf(stderr, "add-color: failed\n"), 1);
    }
}
