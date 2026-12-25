#import <Foundation/Foundation.h>

@class USBMuxTransport;

@protocol USBMuxTransportDelegate <NSObject>
- (void)usbMuxTransport:(USBMuxTransport *)transport didChangeClientConnected:(BOOL)connected;
@end

@interface USBMuxTransport : NSObject

@property (nonatomic, weak) id<USBMuxTransportDelegate> delegate;
@property (nonatomic, assign, readonly) uint16_t port;
@property (nonatomic, assign, readonly) BOOL isClientConnected;

- (instancetype)initWithPort:(uint16_t)port;
- (void)start;
- (void)stop;

/// Sends a fixed 4-byte USB-MIDI event packet directly with TCP_NODELAY & non-blocking I/O.
- (void)sendPacket4:(const uint8_t[4])packet;

@end
