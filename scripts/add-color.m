// add-color IN.car OUT.car NAME RRGGBB: adds a named color to a compiled asset catalog. The icon's largest picture is in there twice, as
// the 512 points of a sharp display and as 1024 points, which macOS shows nowhere. The second goes, and all else stays as it is.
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
- (void)removeAssetForKey:(NSData *)key;
- (NSUInteger)themePart;
- (NSUInteger)themeScale;
- (NSUInteger)themeIdentifier;
- (NSUInteger)themeDimension2;
- (BOOL)setAsset:(NSData *)data forKey:(NSData *)key;
- (void)setRenditionKey:(const Part *)key hotSpot:(CGPoint)at forName:(const char *)name;
- (void)setRenditionCount:(unsigned)n;
- (BOOL)updateBitmapInfo;
- (BOOL)writeToDiskAndCompact:(BOOL)small;
@end

// The key for `parts`, in the order in which this catalog has them.
static NSData *key_of(NSData *format, const Part *parts) {
    const uint32_t *is = format.bytes;
    NSMutableData *key = [NSMutableData dataWithLength:is[2] * 2];
    for (uint32_t i = 0; i < is[2]; i++)
        for (const Part *p = parts; p->what; p++) if (p->what == is[3 + i]) ((uint16_t *)key.mutableBytes)[i] = p->is;
    return key;
}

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
        NSData *format = [car keyFormatData];
        if (!format || !color) return fprintf(stderr, "add-color: this macOS does it another way\n"), 1;
        NSData *key = key_of(format, (Part[]){ name[0], name[1], name[2], scale, { 0, 0 } });
        // The pictures of an icon are part 220, numbered from 1, all of them for sharp displays but that one.
        for (id k in [car allAssetKeys])
            if ([k themePart] == 220 && [k themeScale] == 1)
                [car removeAssetForKey:key_of(format, (Part[]){ name[0], { 2, 220 }, { 17, (uint16_t)[k themeIdentifier] }, { 9, (uint16_t)[k themeDimension2] }, scale, { 0, 0 } })];
        BOOL ok = [car setAsset:[color CSIRepresentationWithCompression:NO] forKey:key];
        [car setRenditionKey:name hotSpot:CGPointMake(0, 0) forName:argv[3]];
        [car setRenditionCount:(unsigned)[car allAssetKeys].count];
        ok = ok && [car updateBitmapInfo] && [car writeToDiskAndCompact:YES];
        return ok ? 0 : (fprintf(stderr, "add-color: failed\n"), 1);
    }
}
