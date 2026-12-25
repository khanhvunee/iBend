#import <Foundation/Foundation.h>

@interface CoreMIDITransport : NSObject

- (void)start;
- (void)stop;
- (void)sendMIDIBytes:(uint8_t)status d1:(uint8_t)d1 d2:(uint8_t)d2;

@end
