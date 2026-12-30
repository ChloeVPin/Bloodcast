// Gets something small from the web. A server that sends more than was asked for is cut off, so that it can't fill the memory.
#import "shared.h"

// One download. macOS calls it on a thread of its own, one call after another.
@interface BloodcastFetch : NSObject <NSURLSessionDataDelegate> {
@public
    NSMutableData *got;
    NSUInteger most;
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

// Gets `url` and gives its body to `done` on the main thread, or nil when that failed or it was longer than
// `most`. Nothing is kept: no cookies, no cache, no login.
void bloodcast_fetch(NSString *url, NSString *accept, NSUInteger most, void (^done)(NSData *)) {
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
    f->done = done;
    NSURLSessionDataTask *task = [session dataTaskWithRequest:ask];
    task.delegate = f;
    [task resume];
}
