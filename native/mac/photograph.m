// Pictures of Bloodcast's own windows, for the self-check.
#import "shared.h"
#include <dlfcn.h>

// Saves the palette or the settings window as macOS shows it, glass included, for the self-check. An app
// may always look at its own windows. Returns 0 when that is not possible.
uint64_t bloodcast_photograph(uint64_t settings, const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSWindow *w = settings ? bloodcast_settings_window() : bloodcast_palette_window();
        CGImageRef (*take)(CGRect, uint32_t, uint32_t, uint32_t) =
            (CGImageRef (*)(CGRect, uint32_t, uint32_t, uint32_t))dlsym(RTLD_DEFAULT, "CGWindowListCreateImage");
        if (!w.visible || !take) return 0;
        CGImageRef image = take(CGRectNull, 1 << 3, (uint32_t)w.windowNumber, 1);
        if (!image) return 0;
        NSData *png = [[[NSBitmapImageRep alloc] initWithCGImage:image] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        CGImageRelease(image);
        return [png writeToFile:bloodcast_text_of(path, len) atomically:YES] ? 1 : 0;
    }
}
