// Allo, the typeface of Bloodcast, from the app and for this process alone.
#import <CoreText/CoreText.h>
#include <dlfcn.h>
#include "shared.h"

// In the app, or beside the sources for an executable that is not in one.
static NSURL *font_file(void) {
    NSURL *in = [NSBundle.mainBundle URLForResource:@"AlloVariable" withExtension:@"ttf"];
    if (in) return in;
    const char *self = bloodcast_self_path();
    NSString *beside = self ? [@(self).stringByDeletingLastPathComponent stringByAppendingPathComponent:@"assets/mac/AlloVariable.ttf"] : nil;
    return beside && [NSFileManager.defaultManager isReadableFileAtPath:beside] ? [NSURL fileURLWithPath:beside] : nil;
}

static NSFont *system_font(CGFloat pt, int role) {
    return [NSFont systemFontOfSize:pt weight:(const CGFloat[]){NSFontWeightRegular, NSFontWeightMedium, NSFontWeightSemibold, NSFontWeightBold}[k_type[role].plain]];
}

// Allo has only two Greek letters, and not all that Kazakh needs. A word would be in two fonts, so these languages keep
// the system's.
static bool lacks_letters(void) {
    uint32_t turn;
    const char *language = bloodcast_language(&turn);
    return !strcmp(language, "el") || !strcmp(language, "kk");
}

// What the letters of `role` are at any size. The system's font takes their place when the file is not there.
static NSFontDescriptor *look_of(int role) {
    static NSFontDescriptor *all[TYPES], *systems[TYPES];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *file = font_file();
        NSArray *found = file ? CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)file)) : nil;
        for (int i = 0; i < TYPES; i++) {
            NSFont *plain = system_font(13, i);
            all[i] = systems[i] = plain.fontDescriptor;
            // A timer does not shake in these languages either.
            if (k_type[i].even) systems[i] = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular].fontDescriptor;
            if (!found.count) continue;
            const TypeLook *l = &k_type[i];
            // An arrow that somebody typed stays as it was typed.
            NSMutableArray *how = [@[@{(id)kCTFontOpenTypeFeatureTag: @"clig", (id)kCTFontOpenTypeFeatureValue: @0}] mutableCopy];
            if (l->even) [how addObject:@{(id)kCTFontOpenTypeFeatureTag: @"tnum", (id)kCTFontOpenTypeFeatureValue: @1}];
            if (l->capitals) [how addObject:@{(id)kCTFontOpenTypeFeatureTag: @"case", (id)kCTFontOpenTypeFeatureValue: @1}];
            NSMutableDictionary *with = [@{
                (id)kCTFontVariationAttribute: @{@((uint32_t)'wght'): @(l->weight), @((uint32_t)'ROND'): @(l->round)},
                (id)kCTFontFeatureSettingsAttribute: how,
                // Without this the letters keep the shapes for 14 pt at every size.
                (id)kCTFontOpticalSizeAttribute: @"auto",
            } mutableCopy];
            // Letters that Allo lacks come from where the system's own font takes them, and first from that font.
            NSArray *others = CFBridgingRelease(CTFontCopyDefaultCascadeListForLanguages((__bridge CTFontRef)plain, (__bridge CFArrayRef)NSLocale.preferredLanguages));
            if (others) with[(id)kCTFontCascadeListAttribute] = others;
            all[i] = [(NSFontDescriptor *)found.firstObject fontDescriptorByAddingAttributes:with];
        }
    });
    return lacks_letters() ? systems[role] : all[role];
}

NSFont *bloodcast_font(CGFloat pt, int role) { return [NSFont fontWithDescriptor:look_of(role) size:pt] ?: system_font(pt, role); }

// What CoreText itself has under `name`, for the two functions below, which stand in front of its own.
static void *theirs(const char *name) { return dlsym(RTLD_NEXT, name); }

// Blood can only ask for a font by its name, and then has neither its axes nor the fonts for other scripts. So this is
// found before CoreText's own by what is linked with it, and answers for the names that type.blood gives.
CTFontDescriptorRef CTFontDescriptorCreateMatchingFontDescriptor(CTFontDescriptorRef want, CFSetRef needs) {
    @autoreleasepool {
        NSString *name = CFBridgingRelease(CTFontDescriptorCopyAttribute(want, kCTFontFamilyNameAttribute));
        int role = [name hasPrefix:@"Bloodcast "] ? [name substringFromIndex:10].intValue : -1;
        if (role >= 0 && role < TYPES) return (CTFontDescriptorRef)CFBridgingRetain(look_of(role));
    }
    CTFontDescriptorRef (*find)(CTFontDescriptorRef, CFSetRef) = theirs("CTFontDescriptorCreateMatchingFontDescriptor");
    return find ? find(want, needs) : NULL;
}

// Allo leaves more room under its letters than the system's font does, and Blood would put them half a point too high in
// rows and keys. With the system's measure they stand in the middle.
CGFloat CTFontGetDescent(CTFontRef font) {
    static CGFloat (*of)(CTFontRef);
    static dispatch_once_t once;
    dispatch_once(&once, ^{ of = theirs("CTFontGetDescent"); });
    CFStringRef family = CTFontCopyFamilyName(font);
    bool ours = family && CFEqual(family, CFSTR("Allo Variable"));
    if (family) CFRelease(family);
    if (!ours) return of ? of(font) : 0;
    static CGFloat share;
    static dispatch_once_t measured;
    dispatch_once(&measured, ^{ share = -system_font(100, TYPE_TEXT).descender / 100; });
    return share * CTFontGetSize(font);
}
