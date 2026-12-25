#import "MIDIEngine.h"
#import "USBMuxTransport.h"
#import "CoreMIDITransport.h"
#import "USBGadgetTransport.h"
#include <math.h>

@interface MIDIEngine () <USBMuxTransportDelegate>
@property (nonatomic, strong) USBMuxTransport *usbMuxTransport;
@property (nonatomic, strong) CoreMIDITransport *coreMIDITransport;
@property (nonatomic, strong) USBGadgetTransport *usbGadgetTransport;
@property (nonatomic, assign, readwrite) uint16_t lastPitchBend14;
@property (nonatomic, assign, readwrite) IBendConnectionState connectionState;
@end

@implementation MIDIEngine

+ (instancetype)sharedEngine {
    static MIDIEngine *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[MIDIEngine alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _midiChannel = 0;
        _lastPitchBend14 = 8192;
        _connectionState = IBendConnectionStateWaiting;
        _usbMuxTransport = [[USBMuxTransport alloc] initWithPort:24850];
        _usbMuxTransport.delegate = self;
        _coreMIDITransport = [[CoreMIDITransport alloc] init];
        _usbGadgetTransport = [[USBGadgetTransport alloc] init];
    }
    return self;
}

- (void)start {
    [self.coreMIDITransport start];
    [self.usbMuxTransport start];
    [self refreshConnectionState];
}

- (void)stop {
    [self sendRawPitchBend14:8192 force:YES];
    [self.usbGadgetTransport deactivate];
    [self.usbMuxTransport stop];
    [self.coreMIDITransport stop];
}

- (void)setExperimentalGadgetEnabled:(BOOL)experimentalGadgetEnabled {
    _experimentalGadgetEnabled = experimentalGadgetEnabled;
    if (experimentalGadgetEnabled) {
        [self.usbGadgetTransport attemptActivate];
    } else {
        [self.usbGadgetTransport deactivate];
    }
    [self refreshConnectionState];
}

- (void)sendNormalizedPitchBend:(double)normalized force:(BOOL)force {
    if (normalized > 1.0) normalized = 1.0;
    if (normalized < -1.0) normalized = -1.0;

    uint16_t value14;
    if (fabs(normalized) < 0.0001) {
        value14 = 8192;
    } else if (normalized > 0.0) {
        value14 = (uint16_t)llround(8192.0 + normalized * 8191.0);
    } else {
        value14 = (uint16_t)llround(8192.0 + normalized * 8192.0);
    }

    if (value14 > 16383) value14 = 16383;
    [self sendRawPitchBend14:value14 force:force];
}

- (void)sendRawPitchBend14:(uint16_t)value14 force:(BOOL)force {
    if (value14 > 16383) value14 = 16383;
    if (!force && value14 == self.lastPitchBend14) {
        return;
    }
    self.lastPitchBend14 = value14;

    uint8_t status = (uint8_t)(0xE0 | (self.midiChannel & 0x0F));
    uint8_t lsb = (uint8_t)(value14 & 0x7F);
    uint8_t msb = (uint8_t)((value14 >> 7) & 0x7F);

    // USB-MIDI 1.0 Event Packet (Cable 0, CIN 0xE = Pitch Bend)
    uint8_t usbMidiPacket[4] = { 0x0E, status, lsb, msb };

    [self.usbMuxTransport sendPacket4:usbMidiPacket];
    [self.coreMIDITransport sendMIDIBytes:status d1:lsb d2:msb];
    if (self.experimentalGadgetEnabled && self.usbGadgetTransport.isActive) {
        [self.usbGadgetTransport sendUSBMIDIPacket4:usbMidiPacket];
    }
}

- (NSString *)runUSBGadgetProbe {
    NSString *report = [self.usbGadgetTransport runDiagnosticProbe];
    [self refreshConnectionState];
    return report;
}

#pragma mark - USBMuxTransportDelegate

- (void)usbMuxTransport:(USBMuxTransport *)transport didChangeClientConnected:(BOOL)connected {
    if (connected) {
        // Send current centered pitch bend immediately on connect
        [self sendRawPitchBend14:self.lastPitchBend14 force:YES];
    }
    [self refreshConnectionState];
}

- (void)refreshConnectionState {
    IBendConnectionState state = IBendConnectionStateWaiting;
    NSString *detail = @"Plug USB & run iBendBridge";

    if (self.usbGadgetTransport.isActive) {
        state = IBendConnectionStateUSBGadgetActive;
        detail = @"USB MIDI Gadget Active";
    } else if (self.usbMuxTransport.isClientConnected) {
        state = IBendConnectionStateUSBMuxConnected;
        detail = @"USB Ready (<2ms)";
    }

    self.connectionState = state;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate midiEngineDidUpdateConnectionState:state detail:detail];
    });
}

@end
