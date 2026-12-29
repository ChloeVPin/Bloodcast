// The apps that are kept in the Dock, as the Dock writes them down. These only make new lists out of old ones, for
// tests/native/dock.m, and never touch a tile of another app.
#import <Foundation/Foundation.h>

// Where the app of a tile is, or nil for a folder, a spacer or anything else.
static NSString *dock_path(id tile) {
    NSDictionary *data = [tile isKindOfClass:NSDictionary.class] ? tile[@"tile-data"] : nil;
    NSDictionary *file = [data isKindOfClass:NSDictionary.class] ? data[@"file-data"] : nil;
    NSString *at = [file isKindOfClass:NSDictionary.class] ? file[@"_CFURLString"] : nil;
    if (![at isKindOfClass:NSString.class] || !at.length) return nil;
    // Older ones are a plain path.
    NSString *path = [at hasPrefix:@"/"] ? at : [NSURL URLWithString:at].path;
    return path.length > 1 && [path hasSuffix:@"/"] ? [path substringToIndex:path.length - 1] : path;
}

// A letter with an accent can be written in two ways.
static NSString *dock_spelt(NSString *path) { return path.precomposedStringWithCanonicalMapping; }

// Safari is a link to where it really is. Only what has the same name is looked at that closely, which takes time.
static bool dock_same(NSString *a, NSString *b) {
    if (!a || !b || ![dock_spelt(a.lastPathComponent) isEqualToString:dock_spelt(b.lastPathComponent)]) return false;
    return [dock_spelt(a) isEqualToString:dock_spelt(b)] || [dock_spelt(a.stringByResolvingSymlinksInPath) isEqualToString:dock_spelt(b.stringByResolvingSymlinksInPath)];
}

static bool dock_has(NSArray *tiles, NSString *path) {
    for (id tile in tiles) if (dock_same(dock_path(tile), path)) return true;
    return false;
}

// `tiles` with the app at `path` as the last one, or without it.
static NSArray *dock_with(NSArray *tiles, NSString *path) {
    if (dock_has(tiles, path)) return tiles;
    NSDictionary *file = @{ @"_CFURLString": [NSURL fileURLWithPath:path isDirectory:YES].absoluteString, @"_CFURLStringType": @15 };
    return [tiles arrayByAddingObject:@{ @"tile-type": @"file-tile", @"tile-data": @{ @"file-data": file, @"file-label": path.lastPathComponent.stringByDeletingPathExtension } }];
}
static NSArray *dock_without(NSArray *tiles, NSString *path) {
    NSMutableArray *out = [NSMutableArray array];
    for (id tile in tiles) if (!dock_same(dock_path(tile), path)) [out addObject:tile];
    return out;
}
