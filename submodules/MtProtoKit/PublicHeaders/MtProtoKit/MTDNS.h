#import <Foundation/Foundation.h>

@class MTSignal;

typedef void (^MTDNSDoHResolver)(NSString *hostname, void (^completion)(NSString *_Nullable result));

@interface MTDNS : NSObject

@property (class, nonatomic, copy, nullable) MTDNSDoHResolver dohResolver;

+ (MTSignal *)resolveHostnameNative:(NSString *)hostname port:(int32_t)port;
+ (MTSignal *)resolveHostnameUniversal:(NSString *)hostname port:(int32_t)port;

@end
