#import "CoreMIDITransport.h"
#import <CoreMIDI/CoreMIDI.h>

@interface CoreMIDITransport () {
    MIDIClientRef _client;
    MIDIEndpointRef _virtualSource;
    BOOL _started;
}
@end

@implementation CoreMIDITransport

- (void)start {
    if (_started) return;

    OSStatus err = MIDIClientCreate(CFSTR("iBend"), NULL, NULL, &_client);
    if (err != noErr) return;

    err = MIDISourceCreate(_client, CFSTR("iBend Pitch Bend"), &_virtualSource);
    if (err != noErr) {
        MIDIClientDispose(_client);
        _client = 0;
        return;
    }

    _started = YES;
}

- (void)stop {
    if (!_started) return;
    if (_virtualSource) {
        MIDIEndpointDispose(_virtualSource);
        _virtualSource = 0;
    }
    if (_client) {
        MIDIClientDispose(_client);
        _client = 0;
    }
    _started = NO;
}

- (void)sendMIDIBytes:(uint8_t)status d1:(uint8_t)d1 d2:(uint8_t)d2 {
    if (!_started || !_virtualSource) return;

    uint8_t buffer[64];
    MIDIPacketList *packetList = (MIDIPacketList *)buffer;
    MIDIPacket *packet = MIDIPacketListInit(packetList);
    const Byte data[3] = { status, d1, d2 };
    packet = MIDIPacketListAdd(packetList, sizeof(buffer), packet, 0, 3, data);
    if (packet != NULL) {
        MIDIReceived(_virtualSource, packetList);
    }
}

@end
