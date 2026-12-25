#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, IBendConnectionState) {
    IBendConnectionStateWaiting = 0,
    IBendConnectionStateUSBMuxConnected = 1,
    IBendConnectionStateUSBGadgetActive = 2
};

@protocol IBendEngineDelegate <NSObject>
- (void)midiEngineDidUpdateConnectionState:(IBendConnectionState)state detail:(NSString *)detail;
@end

@interface MIDIEngine : NSObject

@property (nonatomic, weak) id<IBendEngineDelegate> delegate;
@property (nonatomic, assign) uint8_t midiChannel; // 0..15 (default 0 = Ch 1)
@property (nonatomic, assign, readonly) uint16_t lastPitchBend14; // 0..16383, center 8192
@property (nonatomic, assign, readonly) IBendConnectionState connectionState;
@property (nonatomic, assign) BOOL experimentalGadgetEnabled;

+ (instancetype)sharedEngine;

- (void)start;
- (void)stop;

/// Send normalized pitch bend in [-1.0, +1.0]. Center is 0.0 (8192).
- (void)sendNormalizedPitchBend:(double)normalized force:(BOOL)force;

/// Send raw 14-bit pitch bend [0..16383]. Center is 8192.
- (void)sendRawPitchBend14:(uint16_t)value14 force:(BOOL)force;

/// Runs experimental IOUSBDeviceController probe and returns human-readable diagnostic log.
- (NSString *)runUSBGadgetProbe;

@end
