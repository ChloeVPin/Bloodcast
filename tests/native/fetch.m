// Checks that a download ends at its limit, also when the server never says how much it sends. Nothing goes over the network: the server
// is made up.
#import "../../native/mac/shared.h"
#include <objc/runtime.h>
#include <stdatomic.h>
#include "stand_ins.inc"
#include "../../native/kept_picture.inc"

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

uint64_t bloodcast_get(const uint8_t *url, size_t len);
uint64_t bloodcast_got(uint64_t first, uint64_t count);
void bloodcast_get_drop(uint64_t first, uint64_t count);
static uint64_t want(const char *url) { return bloodcast_get((const uint8_t *)url, strlen(url)); }

// What extensions want: all of it in order, nothing of what failed, and nothing from elsewhere.
static void check_wanted(void) {
    uint64_t first = want("https://made.up/small");
    want("https://made.up/gone");
    want("https://made.up/moved");
    want("https://made.up/small");
    for (int i = 0; i < 500 && !bloodcast_got(first, 4); i++) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    NSMutableData *is = [NSMutableData data];
    [is appendBytes:"1000\n" length:5], [is increaseLengthBy:1000], [is appendBytes:"-1\n-1\n1000\n" length:11], [is increaseLengthBy:1000];
    check(bloodcast_got(first, 4) && [bloodcast_gets_taken(first, 4) isEqual:is], "what extensions want did not come as it should");
    first = want("https://made.up/small");
    bloodcast_get_drop(first, 1);
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    check(!bloodcast_got(first, 1), "what nobody waits for was kept");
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
    @autoreleasepool { check_wanted(); check_pictures(); }
    if (!g_failed) puts("fetch ok");
    return g_failed;
}
