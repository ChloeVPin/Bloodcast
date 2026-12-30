// Reading what was copied. An app may only promise what it copies, and hand it over when somebody reads it. When it hangs, whoever
// reads waits until it goes on, without end. And a large picture takes a second to become a PNG. So this never happens on the main
// thread, which can still ask the clipboard everything else meanwhile.
#import "shared.h"
#include <CommonCrypto/CommonDigest.h>
#include <stdatomic.h>

// After this long, in seconds, somebody who waits for a copy is told that it does not come.
static const CFTimeInterval kLongest = 1;
// A larger picture would take gigabytes of memory on its way to a PNG.
static const NSUInteger kLargest = 400000000;

// What is on the clipboard under one stamp. It belongs to the thread that reads it until it is `done`.
@interface BloodcastCopied : NSObject {
@public
    int64_t stamp;
    NSInteger count;
    uint64_t most;
    CFAbsoluteTime since;
    NSString *files, *text, *about;
    NSData *picture;
    uint64_t name;
    // How the text looks, or nil. Known when it is `styled`.
    NSData *style;
    _Atomic bool done, styled;
}
@end
@implementation BloodcastCopied
@end

// The last one that was asked for. Only the main thread has it.
static BloodcastCopied *g_copied;

// Whether files are copied. Finder has their names as a text too. An app may add a file to a picture, but then there is no
// text, and the file is soon gone.
static BOOL has_files(NSPasteboard *pb) {
    return [pb availableTypeFromArray:@[NSPasteboardTypeFileURL]] && ([pb availableTypeFromArray:@[NSPasteboardTypeString]] || ![pb availableTypeFromArray:@[NSPasteboardTypePNG, NSPasteboardTypeTIFF]]);
}

static NSString *files_on(NSPasteboard *pb) {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSURL *url in [pb readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}]) {
        NSString *path = url.filePathURL.path;
        if (path.length && ![path containsString:@"\n"]) [paths addObject:path];
    }
    return [paths componentsJoinedByString:@"\n"];
}

uint64_t bloodcast_picture_name(NSData *d) {
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, hash);
    uint64_t name;
    memcpy(&name, hash, sizeof name);
    // Blood counts with a sign when it reads numbers.
    name &= INT64_MAX;
    return name ?: 1;
}

static void read_picture(BloodcastCopied *c, NSPasteboard *pb) {
    NSData *d = [pb dataForType:NSPasteboardTypePNG];
    if (!d) {
        NSData *tiff = [pb dataForType:NSPasteboardTypeTIFF];
        if (tiff && tiff.length < kLargest) d = [[NSBitmapImageRep imageRepWithData:tiff] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    }
    if (!d.length || d.length > c->most) return;
    CGImageSourceRef s = CGImageSourceCreateWithData((__bridge CFDataRef)d, NULL);
    NSDictionary *p = s ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(s, 0, NULL)) : nil;
    if (s) CFRelease(s);
    double w = [p[(__bridge id)kCGImagePropertyPixelWidth] doubleValue], h = [p[(__bridge id)kCGImagePropertyPixelHeight] doubleValue];
    if (w < 1 || h < 1) return;
    c->picture = d;
    c->name = bloodcast_picture_name(d);
    c->about = [NSString stringWithFormat:@"%llu\t%.0f\t%.0f\t%lu", c->name, w, h, (unsigned long)d.length];
}

// How a text looks: eight bytes with the length of its HTML, that, and then its RTF. A long text is only a text.
static NSData *style_of(NSPasteboard *pb, NSString *text) {
    if (!text.length || text.length > 100000) return nil;
    NSData *html = [pb dataForType:NSPasteboardTypeHTML], *rtf = [pb dataForType:NSPasteboardTypeRTF];
    if (!html.length && !rtf.length) return nil;
    uint64_t size = html.length;
    NSMutableData *all = [NSMutableData dataWithBytes:&size length:sizeof size];
    if (html) [all appendData:html];
    if (rtf) [all appendData:rtf];
    return all;
}

// Reads the clipboard in the background, for a `stamp` just returned by `bloodcast_clipboard_stamp`: files, else a text, else a
// picture of at most `most` bytes. Returns 1 once the three calls below can tell, 0 until then, or 2 when that takes long.
uint64_t bloodcast_clipboard_ready(int64_t stamp, uint64_t most) {
    // A secret is not read at all.
    if (stamp <= 0) return 1;
    BloodcastCopied *c = g_copied;
    if (c && c->stamp == stamp && c->most >= most) return c->done ? 1 : CFAbsoluteTimeGetCurrent() - c->since > kLongest ? 2 : 0;
    c = g_copied = [BloodcastCopied new];
    c->stamp = stamp;
    c->most = most;
    c->since = CFAbsoluteTimeGetCurrent();
    c->count = NSPasteboard.generalPasteboard.changeCount;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSPasteboard *pb = NSPasteboard.generalPasteboard;
            if (has_files(pb)) c->files = files_on(pb);
            else if (!(c->text = [pb stringForType:NSPasteboardTypeString]).length && c->most) read_picture(c, pb);
        }
        c->done = true;
        __weak BloodcastCopied *read = c;
        dispatch_async(dispatch_get_main_queue(), ^{ bloodcast_wake_loop(); });
        // An app may take its time for this one, and only the history waits for it.
        @autoreleasepool { c->style = c->text.length ? style_of(NSPasteboard.generalPasteboard, c->text) : nil; }
        c->styled = true;
        dispatch_async(dispatch_get_main_queue(), ^{ bloodcast_wake_loop(); });
        // What nobody came for must not stay in memory.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (read && g_copied == read) g_copied = nil; });
    });
    return 0;
}

// What was read for `stamp`, or nil when that is not what is on the clipboard now: it changed or was marked while it was read.
static BloodcastCopied *copied(int64_t stamp) {
    BloodcastCopied *c = g_copied;
    if (c && c->stamp == stamp && c->done && bloodcast_clipboard_stamp() == stamp && !bloodcast_lent_stamp() && NSPasteboard.generalPasteboard.changeCount == c->count) return c;
    // One that is still being read may come yet.
    if (!c || c->done) g_copied = nil;
    return nil;
}

// Hands over one of them, once.
static int64_t handed(NSString *text, uint8_t *out, size_t cap) {
    if (!text.length) return 0;
    g_copied = nil;
    return (int64_t)bloodcast_put_text(text, out, cap);
}

// Writes the path of each copied file on a line. Returns the length, 0 when there are none, or -1 when it isn't there for this
// `stamp`, as with the next two.
int64_t bloodcast_clipboard_files(int64_t stamp, uint8_t *out, size_t cap) {
    @autoreleasepool {
        BloodcastCopied *c = copied(stamp);
        return c ? handed(c->files, out, cap) : -1;
    }
}

// Writes the copied text. Returns its byte count, or 0 when there is none. When it does not fit that is all.
int64_t bloodcast_clipboard_text(int64_t stamp, uint8_t *out, size_t cap) {
    @autoreleasepool {
        BloodcastCopied *c = copied(stamp);
        size_t size = c ? [c->text lengthOfBytesUsingEncoding:NSUTF8StringEncoding] : 0;
        return size > cap ? (int64_t)size : c ? handed(c->text, out, cap) : -1;
    }
}

// Keeps how the copied text looks, beside the pictures, when that takes at most `most` bytes. Writes its number and its bytes, or
// returns -2 while it is still being read.
int64_t bloodcast_clipboard_style(int64_t stamp, uint64_t most, uint8_t *out, size_t cap) {
    @autoreleasepool {
        BloodcastCopied *c = copied(stamp);
        if (!c) return -1;
        // It is a plain text for one who waited long enough.
        if (!c->styled) return CFAbsoluteTimeGetCurrent() - c->since > kLongest ? 0 : -2;
        if (!c->style || c->style.length > most) return 0;
        uint64_t name = bloodcast_picture_name(c->style);
        bloodcast_keep_picture(name, c->style);
        return (int64_t)bloodcast_put_text([NSString stringWithFormat:@"%llu\t%lu", name, (unsigned long)c->style.length], out, cap);
    }
}

// Puts a text back on the clipboard with how it looked. Returns 0, with nothing changed, when that is gone.
uint64_t bloodcast_style_copy(uint64_t style, const uint8_t *text, size_t len) {
    @autoreleasepool {
        NSData *all = bloodcast_picture(style);
        NSString *words = bloodcast_text_of(text, len);
        uint64_t size;
        if (all.length < sizeof size || !words) return 0;
        memcpy(&size, all.bytes, sizeof size);
        if (size > all.length - sizeof size) return 0;
        NSData *html = [all subdataWithRange:NSMakeRange(sizeof size, size)], *rtf = [all subdataWithRange:NSMakeRange(sizeof size + size, all.length - sizeof size - size)];
        NSPasteboard *pb = NSPasteboard.generalPasteboard;
        [pb clearContents];
        if (html.length) [pb setData:html forType:NSPasteboardTypeHTML];
        if (rtf.length) [pb setData:rtf forType:NSPasteboardTypeRTF];
        return [pb setString:words forType:NSPasteboardTypeString];
    }
}

// Keeps the copied picture. Writes its number, width, height and bytes.
int64_t bloodcast_clipboard_picture(int64_t stamp, uint8_t *out, size_t cap) {
    @autoreleasepool {
        BloodcastCopied *c = copied(stamp);
        if (!c) return -1;
        if (c->picture) bloodcast_keep_picture(c->name, c->picture);
        return handed(c->about, out, cap);
    }
}
