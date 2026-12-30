// Something to send that is read from files while it goes (sent.h).
@interface BloodcastUpload : NSObject
// Four parts for each piece, see `sent_open`. Returns nil when one of the files can't be sent.
- (instancetype)initWithParts:(NSArray<NSString *> *)parts secrets:(NSString *)secrets;
- (NSString *)type;
- (int64_t)length;
- (NSInputStream *)streamFor:(NSURLSessionTask *)task;
- (void)end;
@end
// `bloodcast_fetch_for` with that for a body.
void bloodcast_send_for(NSMutableURLRequest *ask, BloodcastUpload *upload, NSUInteger most, void (^done)(NSData *, NSInteger));
