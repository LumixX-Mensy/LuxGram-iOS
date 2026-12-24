#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>

NS_ASSUME_NONNULL_BEGIN

/// Speaks with another voice: 1 a child, 2 a girl, 3 a man, 4 a rough man, 5 a demon. The own voice cannot be computed
/// from the result, see Core/lux_voice.h. As much sound comes out as goes in, only about 60 ms later.
@interface LuxVoiceChanger : NSObject

/// One channel, any usual rate.
- (instancetype)initWithVoice:(NSInteger)voice rate:(double)rate NS_SWIFT_NAME(init(voice:rate:));
- (instancetype)init NS_UNAVAILABLE;

/// What can be said already, 16-bit samples as well.
- (NSData *)change:(const int16_t *)samples count:(NSInteger)count NS_SWIFT_NAME(change(_:count:));

/// The rest of what went in, for a pause or the end. What comes after it is spoken by the same person.
- (NSData *)finishPart NS_SWIFT_NAME(finishPart());

@end

/// The same for the sound a camera delivers. Every buffer comes out with its own time and format.
@interface LuxSoundChanger : NSObject

- (instancetype)initWithVoice:(NSInteger)voice NS_SWIFT_NAME(init(voice:));
- (instancetype)init NS_UNAVAILABLE;

/// Before every part of a recording. What was not said of the part before is forgotten, the person stays the same.
- (void)beginPart;

/// Gives the buffers that are ready, none or several. A sound it does not understand is left out: silence is better than
/// the own voice.
- (void)change:(CMSampleBufferRef)buffer give:(void (NS_NOESCAPE ^)(CMSampleBufferRef buffer))give NS_SWIFT_NAME(change(_:give:));

@end

NS_ASSUME_NONNULL_END
