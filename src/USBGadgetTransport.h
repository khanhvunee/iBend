#import <Foundation/Foundation.h>

@interface USBGadgetTransport : NSObject

@property (nonatomic, assign, readonly) BOOL isActive;

/// Attempts to probe and activate experimental IOUSBDeviceController MIDI gadget mode.
- (BOOL)attemptActivate;

/// Restores default USB configuration if modified.
- (void)deactivate;

/// Sends a 4-byte USB-MIDI 1.0 Event Packet [CIN, status, d1, d2] if active.
- (void)sendUSBMIDIPacket4:(const uint8_t[4])packet;

/// Runs a safe diagnostic probe on IOUSBDeviceController and IORegistry and returns a detailed log.
- (NSString *)runDiagnosticProbe;

@end
