// Checks that a download ends at its limit, also when the server never says how much it sends. Nothing goes over the network: the server
// is made up.
#import "../../native/mac/shared.h"
#import "../../native/mac/upload.h"
#include <objc/runtime.h>
#include <stdatomic.h>
#include "stand_ins.inc"
#include "../../native/kept_picture.inc"
#include "../../native/drawn_picture.inc"

uint64_t bloodcast_trash(const uint8_t *path, size_t n) { (void)path, (void)n; return 0; }

uint64_t bloodcast_market_index(const uint8_t *bytes, size_t size, uint64_t arm) {
    (void)bytes, (void)size, (void)arm;
    return 0;
}

static _Atomic long g_sent, g_stops;
enum { PART = 1 << 16, ENDS = 32 << 20 };

// Its address tells what it does: /small, /long says how much it is, /endless does not, /gone and /plain.
@interface MadeUpServer : NSURLProtocol { _Atomic bool _over; }
@end
@implementation MadeUpServer
+ (BOOL)canInitWithRequest:(NSURLRequest *)r { (void)r; return YES; }
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)r { return r; }
- (void)startLoading {
    NSString *what = self.request.URL.path;
    long all = [what isEqual:@"/small"] || [what isEqual:@"/plain"] || [what isEqual:@"/gone"] ? 1000 : ENDS;
    NSDictionary *letters = @{@"/named": @"text/html; charset=ISO-8859-15", @"/inside": @"text/html", @"/utf8": @"text/plain; charset=latin1", @"/unknown": @"text/plain; charset=nonsense", @"/picture": @"image/png"};
    if (letters[what]) {
        NSData *said = [what isEqual:@"/utf8"] ? [@"é€" dataUsingEncoding:NSUTF8StringEncoding] : [NSData dataWithBytes:"<meta charset='iso-8859-15'>\xA4\xE9" length:30];
        [self.client URLProtocol:self didReceiveResponse:[[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:200 HTTPVersion:@"HTTP/1.1" headerFields:@{@"Content-Type": letters[what]}] cacheStoragePolicy:NSURLCacheStorageNotAllowed];
        [self.client URLProtocol:self didLoadData:said];
        [self.client URLProtocolDidFinishLoading:self];
        return;
    }
    if ([what isEqual:@"/moved"]) {
        NSURLRequest *next = [NSURLRequest requestWithURL:[NSURL URLWithString:@"https://else.where/small"]];
        NSHTTPURLResponse *r = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:302 HTTPVersion:@"HTTP/1.1" headerFields:@{@"Location": @"https://else.where/small"}];
        [self.client URLProtocol:self wasRedirectedToRequest:next redirectResponse:r];
        // Whoever does not go there gets this page.
        [self.client URLProtocol:self didReceiveResponse:r cacheStoragePolicy:NSURLCacheStorageNotAllowed];
        [self.client URLProtocolDidFinishLoading:self];
        return;
    }
    NSURL *url = [what isEqual:@"/plain"] ? [NSURL URLWithString:@"http://made.up/plain"] : self.request.URL;
    NSHTTPURLResponse *r = [[NSHTTPURLResponse alloc] initWithURL:url statusCode:[what isEqual:@"/gone"] ? 404 : 200 HTTPVersion:@"HTTP/1.1"
                                                     headerFields:[what isEqual:@"/endless"] ? @{} : @{@"Content-Length": @(all).stringValue}];
    [self.client URLProtocol:self didReceiveResponse:r cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        for (long at = 0; at < all && !self->_over; at += PART) {
            [self.client URLProtocol:self didLoadData:[NSMutableData dataWithLength:(NSUInteger)MIN(PART, all - at)]];
            g_sent += MIN(PART, all - at);
            usleep(500);
        }
        if (!self->_over) [self.client URLProtocolDidFinishLoading:self];
    });
}
- (void)stopLoading { _over = true, g_stops++; }
@end

static NSURLSessionConfiguration *(*g_plain)(id, SEL);
static NSURLSessionConfiguration *made_up(id self, SEL name) {
    NSURLSessionConfiguration *how = g_plain(self, name);
    how.protocolClasses = @[MadeUpServer.class];
    return how;
}

// How many bytes came, or -1.
static long get(NSString *what, NSUInteger most) {
    __block long n = -2;
    g_sent = 0;
    bloodcast_fetch([@"https://made.up" stringByAppendingString:what], @"*/*", most, ^(NSData *data) { n = data ? (long)data.length : -1; });
    for (int i = 0; i < 500 && n == -2; i++) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    return n;
}
static int g_failed;
static void check(BOOL ok, const char *what) { if (!ok) { printf("fetch: %s\n", what); g_failed = 1; } }

// What extensions want: what the server said when it hands nothing over, and nothing from elsewhere.
static void check_wanted(void) {
    __block int left = 3;
    __block NSString *all = @"";
    for (NSString *what in @[@"small", @"gone", @"moved"])
        bloodcast_fetch_for([NSURLRequest requestWithURL:[NSURL URLWithString:[@"https://made.up/" stringByAppendingString:what]]], 5000, ^(NSData *data, NSInteger said) {
            all = [all stringByAppendingFormat:@"%@ %ld %ld, ", what, data ? (long)data.length : -1, (long)said];
            left--;
        });
    for (int i = 0; i < 500 && left; i++) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    for (NSString *one in @[@"small 1000 200, ", @"gone -1 404, ", @"moved -1 30"]) check([all containsString:one], "what extensions want did not come as it should");
}

// What a site says in letters of its own comes in ours, and what is no text stays as it is.
static void check_letters(void) {
    NSData *(^said)(NSString *, NSString *) = ^(NSString *path, NSString *more) {
        __block NSData *all;
        bloodcast_ask_for([NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://made.up/" stringByAppendingString:path]]], nil, 1000, more, ^(NSData *data, NSInteger code, NSString *head) { (void)code, (void)head, all = data ?: NSData.data; });
        for (int i = 0; i < 500 && !all; i++) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        return all;
    };
    for (NSString *path in @[@"named", @"inside"]) {
        NSString *text = [[NSString alloc] initWithData:said(path, @"text") encoding:NSUTF8StringEncoding];
        check([text hasSuffix:@">€é"], "what was written in other letters was not turned into ours");
        check(said(path, @"").length == 30, "what is kept as a file was changed");
    }
    check([[[NSString alloc] initWithData:said(@"utf8", @"text") encoding:NSUTF8StringEncoding] isEqual:@"é€"], "a site that says the wrong name was believed");
    check(said(@"unknown", @"text").length == 30 && said(@"picture", @"text").length == 30, "something that nobody can read was changed");
}

static void check_pictures(void) {
    for (NSString *path in @[@"small", @"moved", @"endless"]) {
        __block NSInteger length = -2;
        bloodcast_fetch_picture([@"https://made.up/" stringByAppendingString:path], ^(NSData *data) {
            length = data ? (NSInteger)data.length : -1;
        });
        for (int i = 0; i < 500 && length == -2; i++) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        check(length == ([path isEqual:@"small"] ? 1000 : -1), "a picture left its site or went over the limit");
    }
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *dir = [root stringByAppendingPathComponent:@"kept"];
    NSFileManager *fs = NSFileManager.defaultManager;
    check([fs createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil], "could not make a folder");
    [@"one" writeToFile:[dir stringByAppendingPathComponent:@"sample"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [@"two" writeToFile:[root stringByAppendingPathComponent:@"other"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    check(!symlink("../other", [dir stringByAppendingPathComponent:@"link"].fileSystemRepresentation), "could not make a link");
    check(!symlink("..", [dir stringByAppendingPathComponent:@"out"].fileSystemRepresentation), "could not link a directory");
    check(!mkfifo([dir stringByAppendingPathComponent:@"fifo"].fileSystemRepresentation, 0600), "could not make a pipe");
    for (NSString *file in @[@"sample", @"link", @"out/other", @"../other", @"fifo"]) {
        size_t size = 0;
        int fd = kept_picture([NSString stringWithFormat:@"%@\n%@", dir, file].fileSystemRepresentation, &size);
        check([file isEqual:@"sample"] ? fd >= 0 && size == 3 : fd < 0, "a picture must be a regular file inside kept");
        if (fd >= 0) close(fd);
    }
    [fs removeItemAtPath:root error:nil];
}

static bool drawing(const char *text) { return is_drawing((const uint8_t *)text, strlen(text)); }

// A drawing of `count` parts, each of which shows the one before it `many` times.
static NSString *nested(int count, int many) {
    NSMutableString *all = [@"<svg viewBox='0 0 9 9'><mask id='m0'><rect width='9' height='9'/></mask>" mutableCopy];
    for (int i = 1; i <= count; i++) {
        [all appendFormat:@"<mask id='m%d'>", i];
        for (int k = 0; k < many; k++) [all appendFormat:@"<rect width='9' height='9' mask='url(#m%d)'/>", i - 1];
        [all appendString:@"</mask>"];
    }
    return [all stringByAppendingFormat:@"<rect mask='url(#m%d)'/></svg>", count];
}
static NSString *times(int many, NSString *what) { return [@"" stringByPaddingToLength:what.length * (NSUInteger)many withString:what startingAtIndex:0]; }

// Nobody can stop one that is being drawn, so none may take long.
static void check_long_drawings(void) {
    check(!drawing(nested(9, 8).UTF8String) && !drawing(nested(12, 2).UTF8String), "a drawing without an end was taken");
    check(drawing(nested(3, 2).UTF8String), "one with a few masks was not");
    for (NSString *bad in @[@"<filter id='f'/>", @"<x:filter id='f'/>", @"<image href='data:image/png;base64,AAAA'/>", @"<g fill='u&#114;l(#m)'/>", @"<style>g{mask:\\75rl(#m)}</style>"])
        check(!drawing([NSString stringWithFormat:@"<svg>%@</svg>", bad].UTF8String), "one with something heavy in it was taken");
    NSString *shade = @"<linearGradient id=\"a\"><stop/></linearGradient>", *mask = @"<mask id=\"m\"><g/></mask>";
    check(drawing([NSString stringWithFormat:@"<svg>%@%@</svg>", shade, times(400, @"<path fill=\"url(#a)\"/>")].UTF8String), "many shapes with one shade were not taken");
    check(!drawing([NSString stringWithFormat:@"<svg>%@<mask id=\"a\"/>%@</svg>", shade, times(400, @"<path fill=\"url(#a)\"/>")].UTF8String), "a mask went by the name of a shade");
    check(drawing([NSString stringWithFormat:@"<svg><style>.a, .b{mask:url(#m)}</style>%@<g class=\"a\"/>%@</svg>", mask, times(400, @"<g/>")].UTF8String), "a style for one shape was not taken");
    check(!drawing([NSString stringWithFormat:@"<svg><style>.a g{mask:url(#m)}</style>%@<g class=\"a\">%@</g></svg>", mask, times(400, @"<g/>")].UTF8String), "a style for all shapes was");
    check(is_like_drawing((const uint8_t *)"\n<x", 3) && is_like_drawing((const uint8_t *)"\x1F\x8B..", 4) && is_like_drawing((const uint8_t *)"\xFF\xFE<\0", 4), "one that hides was not seen");
    check(!is_like_drawing((const uint8_t *)"\xFF\xD8\xFF", 3) && !is_like_drawing((const uint8_t *)"\x89PNG", 4) && !is_like_drawing((const uint8_t *)"GIF8", 4), "a photo was taken for a drawing");
}

// What is a drawing, and which of them are signs in one color.
static void check_drawings(void) {
    check(drawing("\n<?xml version=\"1.0\"?><!-- made by hand --><svg></svg>") && drawing("<svg viewBox=\"0 0 1 1\"/>"), "a drawing was not seen as one");
    check(!drawing("\x89PNG <svg") && !drawing("<html></html>") && !drawing("<!DOCTYPE svg [<!ENTITY a \"aa\">]><svg>&a;</svg>") && !drawing(""), "something else was taken for a drawing");
    uint8_t black[] = { 0, 0, 0, 255, 0, 0, 0, 0, 200, 0, 0, 20 }, red[] = { 200, 0, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0 }, none[12] = {};
    check(is_sign(black, 3) && !is_sign(red, 3) && !is_sign(none, 3), "a sign in one color was not told from a picture");
    in_ink(black, 2, 0x102030);
    check(black[0] == 0x10 && black[2] == 0x30 && black[3] == 255 && black[4] == 0 && black[7] == 0, "a sign did not get its ink");
}

int main(void) {
    @autoreleasepool {
        g_plain = (void *)method_setImplementation(class_getClassMethod(NSURLSessionConfiguration.class, @selector(ephemeralSessionConfiguration)), (IMP)made_up);
        check(get(@"/small", 1000) == 1000, "what is as long as it may be did not come");
        check(get(@"/small", 999) == -1, "more came than was asked for");
        check(get(@"/gone", 5000) == -1, "a page that says that there is none was taken for it");
        check(get(@"/plain", 5000) == -1, "something came without encryption");
        check(get(@"/long", 1 << 20) == -1 && g_sent < 8 << 20, "a server that says how much it sends was listened to");
        check(get(@"/endless", 1 << 20) == -1 && g_sent < 8 << 20, "a server that sends on and on was listened to");
    }
    @autoreleasepool { check_wanted(); check_letters(); check_pictures(); check_drawings(); check_long_drawings(); }
    if (!g_failed) puts("fetch ok");
    return g_failed;
}
