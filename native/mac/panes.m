// What there is to find in System Settings: the titles and the words that its own search goes by, which every pane has beside
// it in the user's language. Reading them takes a moment, so it is done off the main thread.
#import "shared.h"

static NSString *g_found;

static NSString *one_line(id text) {
    if (![text isKindOfClass:NSString.class]) return @"";
    NSMutableCharacterSet *breaks = [NSMutableCharacterSet newlineCharacterSet];
    [breaks addCharactersInString:@"\t"];
    return [[(NSString *)text componentsSeparatedByCharactersInSet:breaks] componentsJoinedByString:@" "];
}

// The name that System Settings shows for `pane`. All languages are in one file.
static NSString *name_of(NSBundle *pane) {
    NSString *file = [pane pathForResource:@"InfoPlist" ofType:@"loctable"];
    NSDictionary *all = file ? [NSDictionary dictionaryWithContentsOfURL:[NSURL fileURLWithPath:file] error:nil] : nil;
    NSString *language = [NSBundle preferredLocalizationsFromArray:all.allKeys ?: @[] forPreferences:NSLocale.preferredLanguages].firstObject;
    NSDictionary *said = language ? all[language] : nil;
    NSString *name = one_line([said isKindOfClass:NSDictionary.class] ? said[@"CFBundleDisplayName"] : nil);
    if (!name.length) name = one_line([pane objectForInfoDictionaryKey:@"CFBundleDisplayName"]);
    return [name stringByReplacingOccurrencesOfString:@"\u00a0" withString:@" "];
}

// Adds what the pane at `path` has to `out`: lines of its path, the place in the pane, the title, and other words. The first
// has no place, and the name of the pane.
static void read_pane(NSString *path, NSMutableString *out) {
    NSBundle *pane = [NSBundle bundleWithPath:path];
    if (!pane) return;
    // Bloodcast may speak another language, but the pane speaks that of the user.
    NSString *language = [NSBundle preferredLocalizationsFromArray:pane.localizations forPreferences:NSLocale.preferredLanguages].firstObject ?: @"en";
    [out appendFormat:@"%@\t\t%@\t\n", path, name_of(pane)];
    NSArray<NSString *> *files = [pane pathsForResourcesOfType:@"searchTerms" inDirectory:nil forLocalization:language];
    if (!files.count) files = [pane pathsForResourcesOfType:@"searchTerms" inDirectory:nil forLocalization:@"en"];
    for (NSString *file in files) {
        NSDictionary *places = [NSDictionary dictionaryWithContentsOfURL:[NSURL fileURLWithPath:file] error:nil];
        for (NSString *place in [places.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            // The list for the shortcut of Accessibility names everything a second time.
            if ([place hasPrefix:@"AX_feature."]) continue;
            NSDictionary *group = places[place];
            NSArray *all = [group isKindOfClass:NSDictionary.class] ? group[@"localizableStrings"] : nil;
            if (![all isKindOfClass:NSArray.class]) continue;
            for (NSDictionary *each in all) {
                if (![each isKindOfClass:NSDictionary.class]) continue;
                NSString *title = one_line(each[@"title"]);
                if (title.length) [out appendFormat:@"%@\t%@\t%@\t%@\n", path, one_line(place), title, one_line(each[@"index"])];
            }
        }
    }
}

// Reads the panes at `paths`, one in a line.
void bloodcast_panes_ask(const uint8_t *paths, size_t len) {
    NSArray<NSString *> *all = [bloodcast_text_of(paths, len) componentsSeparatedByString:@"\n"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableString *out = [NSMutableString string];
        for (NSString *path in all) @autoreleasepool { read_pane(path, out); }
        dispatch_async(dispatch_get_main_queue(), ^{ g_found = out; bloodcast_wake_loop(); });
    });
}

// Takes what was found, once. With no room for it, only its length.
uint64_t bloodcast_panes_found(uint8_t *out, size_t cap) {
    @autoreleasepool {
        if (!g_found.length || !cap) return [g_found lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        uint64_t n = bloodcast_put_text(g_found, out, cap);
        g_found = nil;
        return n;
    }
}
