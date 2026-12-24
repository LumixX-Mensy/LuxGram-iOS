#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Santa in his sleigh pulls an arc of liquid glass over the screen: before it is one picture, behind it another. All is
/// known from the time alone, in seconds. Places are points of the screen, with y going down.
@interface LuxSantaScene : NSObject

/// `unit` is how many points a unit is, 360 units are the width of a phone.
- (instancetype)initWithSize:(CGSize)size unit:(CGFloat)unit NS_SWIFT_NAME(init(size:unit:));
- (instancetype)init NS_UNAVAILABLE;

/// When he is gone, and when the last snow has fallen.
@property (nonatomic, readonly) double gone;
@property (nonatomic, readonly) double all;

/// What is seen through the glass. Both pictures show the whole screen and have no holes.
- (void)setBefore:(CGImageRef)before after:(CGImageRef)after detail:(CGFloat)detail NS_SWIFT_NAME(setPictures(before:after:detail:));

/// How far the old picture is pushed to the right by the glass.
- (CGFloat)pushAt:(double)time NS_SWIFT_NAME(push(at:));
/// The part of the screen that still shows the old picture. Its edge lies under the middle of the glass.
- (CGPathRef)createRestAt:(double)time CF_RETURNS_RETAINED NS_SWIFT_NAME(rest(at:));
/// The glass and its shadow, all around it is clear. Nil when there is none yet or none any more.
- (nullable CGImageRef)createGlassAt:(double)time CF_RETURNS_RETAINED NS_SWIFT_NAME(glass(at:));

/// The place of the sleigh and the deer. Empty when they are not seen.
- (CGRect)teamFrameAt:(double)time NS_SWIFT_NAME(teamFrame(at:));

/// Three parts, one over the other. The context counts in points of the screen.
- (void)drawBehind:(CGContextRef)context time:(double)time NS_SWIFT_NAME(drawBehind(_:time:));
- (void)drawTeam:(CGContextRef)context time:(double)time NS_SWIFT_NAME(drawTeam(_:time:));
- (void)drawFront:(CGContextRef)context time:(double)time NS_SWIFT_NAME(drawFront(_:time:));

/// The bells are shaken some times: when, and how strongly.
+ (NSInteger)shakeCount;
+ (double)shakeTime:(NSInteger)index NS_SWIFT_NAME(shakeTime(_:));
+ (double)shakeStrength:(NSInteger)index NS_SWIFT_NAME(shakeStrength(_:));

@end

NS_ASSUME_NONNULL_END
