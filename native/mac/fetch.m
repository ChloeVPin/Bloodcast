// Gets something small from the web. A server that sends more than was asked for is cut off, so that it can't fill the memory.
#import "shared.h"

// One download. macOS calls it on a thread of its own, one call after another.
@interface BloodcastFetch : NSObject <NSURLSessionDataDelegate> {
@public
    NSMutableData *got;
    NSUInteger most;
    // It takes no answer from anywhere else than where it asked.
    BOOL stays;
    void (^done)(NSData *);
}
@end
@implementation BloodcastFetch
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))go {
    (void)session, (void)task;
    BOOL ok = [response isKindOfClass:NSHTTPURLResponse.class] && ((NSHTTPURLResponse *)response).statusCode == 200
              && [response.URL.scheme isEqualToString:@"https"] && response.expectedContentLength <= (long long)most;
    got = [NSMutableData data];
    go(ok ? NSURLSessionResponseAllow : NSURLSessionResponseCancel);
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)next completionHandler:(void (^)(NSURLRequest *))go {
    (void)session, (void)task, (void)response;
    go(stays ? nil : next);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    (void)session;
    if (got && got.length + data.length <= most) { [got appendData:data]; return; }
    got = nil;
    [task cancel];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    (void)session, (void)task;
    NSData *all = error ? nil : got;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->done(all);
        bloodcast_wake_loop();
    });
}
@end

static void begin(NSString *url, NSString *accept, NSUInteger most, BOOL stays, void (^done)(NSData *)) {
    static NSURLSession *session;
    if (!session) {
        NSURLSessionConfiguration *how = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        how.timeoutIntervalForRequest = 15;
        how.timeoutIntervalForResource = 30;
        how.HTTPShouldSetCookies = NO;
        how.URLCache = nil;
        how.HTTPAdditionalHeaders = @{@"User-Agent": @"Bloodcast"};
        session = [NSURLSession sessionWithConfiguration:how];
    }
    NSMutableURLRequest *ask = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    [ask setValue:accept forHTTPHeaderField:@"Accept"];
    BloodcastFetch *f = [BloodcastFetch new];
    f->most = most;
    f->stays = stays;
    f->done = done;
    NSURLSessionDataTask *task = [session dataTaskWithRequest:ask];
    task.delegate = f;
    [task resume];
}

// Gets `url` and gives its body to `done` on the main thread, or nil when that failed or it was longer than
// `most`. Nothing is kept: no cookies, no cache, no login.
void bloodcast_fetch(NSString *url, NSString *accept, NSUInteger most, void (^done)(NSData *)) { begin(url, accept, most, NO, done); }

// --- What an extension wants from the web

// What came, by its number: NSNull where nothing did, and no entry while it is under way.
static NSMutableDictionary<NSNumber *, id> *g_got;
static NSMutableSet<NSNumber *> *g_asked;
static uint64_t g_gets;

// Begins to get `url`, at most 4 MB of it and from nowhere else. Returns its number: they are counted on from one to the next.
uint64_t bloodcast_get(const uint8_t *url, size_t len) {
    if (!g_got) { g_got = [NSMutableDictionary dictionary]; g_asked = [NSMutableSet set]; }
    NSNumber *n = @(++g_gets);
    NSString *from = bloodcast_text_of(url, len);
    [g_asked addObject:n];
    if (![NSURL URLWithString:from]) { g_got[n] = NSNull.null; return g_gets; }
    begin(from, @"application/json, */*", 4 << 20, YES, ^(NSData *data) { if ([g_asked containsObject:n]) g_got[n] = data ?: NSNull.null; });
    return g_gets;
}

// Whether all `count` from `first` on are there or will not come.
uint64_t bloodcast_got(uint64_t first, uint64_t count) {
    for (uint64_t i = 0; i < count; i++) if (!g_got[@(first + i)]) return 0;
    return 1;
}

// Hands over what came, each after a line with its length, or -1, and forgets it.
NSData *bloodcast_gets_taken(uint64_t first, uint64_t count) {
    NSMutableData *all = [NSMutableData data];
    for (uint64_t i = 0; i < count; i++) {
        NSNumber *n = @(first + i);
        NSData *one = [g_got[n] isKindOfClass:NSData.class] ? g_got[n] : nil;
        [all appendData:[[NSString stringWithFormat:@"%lld\n", one ? (long long)one.length : -1] dataUsingEncoding:NSUTF8StringEncoding]];
        if (one) [all appendData:one];
        [g_got removeObjectForKey:n];
        [g_asked removeObject:n];
    }
    return all;
}

// Nobody waits for them any more.
void bloodcast_get_drop(uint64_t first, uint64_t count) { (void)bloodcast_gets_taken(first, count); }

#include "../market.h"

static void market_wake(void) { dispatch_async(dispatch_get_main_queue(), ^{ bloodcast_wake_loop(); }); }

static char *market_cache_dir(void) {
    @autoreleasepool {
        NSURL *base = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
        return base ? strdup([base URLByAppendingPathComponent:@"Bloodcast"].fileSystemRepresentation) : NULL;
    }
}

static void market_download(const char *url, size_t limit, MarketJob *job) {
    NSString *from = [NSString stringWithUTF8String:url];
    if (![NSURL URLWithString:from]) { market_received(job, NULL, 0); return; }
    begin(from, @"application/octet-stream", limit, YES, ^(NSData *data) { market_received(job, data.bytes, data.length); });
}
