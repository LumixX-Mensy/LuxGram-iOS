#import <Foundation/Foundation.h>

@class MTSignal;

NS_ASSUME_NONNULL_BEGIN

typedef void (^MTDNSDoHResolver)(NSString *hostname, void (^_Nonnull completion)(NSString *_Nullable result));

@interface MTDNS : NSObject

@property (class, nonatomic, copy, nullable) MTDNSDoHResolver dohResolver;

+ (MTSignal *)resolveHostnameNative:(NSString *)hostname port:(int32_t)port;
+ (MTSignal *)resolveHostnameUniversal:(NSString *)hostname port:(int32_t)port;

@end

NS_ASSUME_NONNULL_END
