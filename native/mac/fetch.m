// Gets something small from the web. A server that sends more than was asked for is cut off, so that it can't fill the memory.
#import "shared.h"
#import "upload.h"

// One download. macOS calls it on a thread of its own, one call after another.
@interface BloodcastFetch : NSObject <NSURLSessionDataDelegate> {
@public
    NSMutableData *got;
    NSUInteger most;
    // It takes no answer from anywhere else than where it asked.
    BOOL stays;
    // What the server said instead of handing it over, such as 404.
    NSInteger said;
    // What is sent from files.
    BloodcastUpload *upload;
    void (^done)(NSData *, NSInteger);
}
@end
@implementation BloodcastFetch
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))go {
    (void)session;
    said = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
    BOOL ok = said >= 200 && said < 300
              && ([response.URL.scheme isEqualToString:@"https"] || (stays && [task.originalRequest.URL.scheme isEqualToString:@"http"])) && response.expectedContentLength <= (long long)most;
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
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task needNewBodyStream:(void (^)(NSInputStream *))go {
    (void)session;
    go([upload streamFor:task]);
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    (void)session, (void)task;
    [upload end];
    NSData *all = error ? nil : got;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->done(all, self->said);
        bloodcast_wake_loop();
    });
}
@end

static void begin(NSURLRequest *ask, NSUInteger most, BOOL stays, BloodcastUpload *upload, void (^done)(NSData *, NSInteger)) {
    // The second is for what takes longer.
    static NSURLSession *sessions[2];
    NSURLSession *session = sessions[upload != nil];
    if (!session) {
        NSURLSessionConfiguration *how = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        how.timeoutIntervalForRequest = upload ? 60 : 15;
        how.timeoutIntervalForResource = upload ? 600 : 30;
        how.HTTPShouldSetCookies = NO;
        how.URLCache = nil;
        how.HTTPAdditionalHeaders = @{@"User-Agent": @"Bloodcast"};
        session = sessions[upload != nil] = [NSURLSession sessionWithConfiguration:how];
    }
    BloodcastFetch *f = [BloodcastFetch new];
    f->most = most;
    f->stays = stays;
    f->upload = upload;
    f->done = done;
    NSURLSessionDataTask *task = upload ? [session uploadTaskWithStreamedRequest:ask] : [session dataTaskWithRequest:ask];
    task.delegate = f;
    [task resume];
}

// Gets `url` and gives its body to `done` on the main thread, or nil when that failed or it was longer than
// `most`. Nothing is kept: no cookies, no cache, no login.
void bloodcast_fetch(NSString *url, NSString *accept, NSUInteger most, void (^done)(NSData *)) {
    NSMutableURLRequest *ask = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    [ask setValue:accept forHTTPHeaderField:@"Accept"];
    begin(ask, most, NO, nil, ^(NSData *data, NSInteger said) { (void)said, done(data); });
}

// The same for an extension: from nowhere else than where `ask` goes. `done` also learns what the server said. Blood lets it ask
// without `https` only on this Mac and in the same network.
void bloodcast_fetch_for(NSURLRequest *ask, NSUInteger most, void (^done)(NSData *, NSInteger)) { begin(ask, most, YES, nil, done); }

void bloodcast_send_for(NSMutableURLRequest *ask, BloodcastUpload *upload, NSUInteger most, void (^done)(NSData *, NSInteger)) {
    // Without a length it would go in chunks, which many servers don't take.
    [ask setValue:@(upload.length).stringValue forHTTPHeaderField:@"Content-Length"];
    // Only we know what stands between the parts of a form.
    if ([upload.type hasPrefix:@"multipart/"] || ![ask valueForHTTPHeaderField:@"Content-Type"]) [ask setValue:upload.type forHTTPHeaderField:@"Content-Type"];
    begin(ask, most, YES, upload, done);
}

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
    NSURLRequest *ask = [NSURLRequest requestWithURL:[NSURL URLWithString:from]];
    bloodcast_fetch_for(ask, limit, ^(NSData *data, NSInteger status) {
        market_received(job, data.bytes, status == 200 ? data.length : 0);
    });
}

void bloodcast_fetch_picture(NSString *url, void (^done)(NSData *)) {
    NSURL *site = [NSURL URLWithString:url];
    if (!site) { done(nil); return; }
    NSMutableURLRequest *ask = [NSMutableURLRequest requestWithURL:site];
    [ask setValue:@"image/*" forHTTPHeaderField:@"Accept"];
    bloodcast_fetch_for(ask, 4 << 20, ^(NSData *data, NSInteger said) { (void)said, done(data); });
}
