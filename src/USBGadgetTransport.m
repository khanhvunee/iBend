#import "USBGadgetTransport.h"
#include <dlfcn.h>
#include <stdint.h>
#include <unistd.h>

typedef CFTypeRef IOUSBDeviceControllerRef;
typedef CFTypeRef IOUSBDeviceDescriptionRef;
typedef uint32_t ibend_io_object_t;

typedef kern_return_t (*fn_IOUSBDeviceControllerCreate)(CFAllocatorRef, IOUSBDeviceControllerRef *);
typedef IOUSBDeviceDescriptionRef (*fn_IOUSBDeviceDescriptionCreateFromDefaults)(CFAllocatorRef);
typedef IOUSBDeviceDescriptionRef (*fn_IOUSBDeviceDescriptionCreateWithType)(CFAllocatorRef, CFStringRef);
typedef kern_return_t (*fn_IOUSBDeviceControllerSetDescription)(IOUSBDeviceControllerRef, IOUSBDeviceDescriptionRef);
typedef int (*fn_IOUSBDeviceDescriptionAppendInterfaceToConfiguration)(IOUSBDeviceDescriptionRef, int, CFStringRef);

typedef CFMutableDictionaryRef (*fn_IOServiceMatching)(const char *);
typedef ibend_io_object_t (*fn_IOServiceGetMatchingService)(uint32_t, CFDictionaryRef);
typedef kern_return_t (*fn_IOObjectRelease)(ibend_io_object_t);

static NSString *FormatIOReturn(kern_return_t kr) {
    return [NSString stringWithFormat:@"0x%08x (%d)", (unsigned int)kr, (int)kr];
}

@interface USBGadgetTransport () {
    void *_iokitHandle;
    IOUSBDeviceControllerRef _controller;
    IOUSBDeviceDescriptionRef _savedDesc;
    fn_IOUSBDeviceControllerCreate _fnControllerCreate;
    fn_IOUSBDeviceDescriptionCreateFromDefaults _fnDescFromDefaults;
    fn_IOUSBDeviceDescriptionCreateWithType _fnDescWithType;
    fn_IOUSBDeviceControllerSetDescription _fnSetDescription;
    fn_IOUSBDeviceDescriptionAppendInterfaceToConfiguration _fnAppendInterface;
    fn_IOServiceMatching _fnIOServiceMatching;
    fn_IOServiceGetMatchingService _fnIOServiceGetMatchingService;
    fn_IOObjectRelease _fnIOObjectRelease;
}
@property (nonatomic, assign, readwrite) BOOL isActive;
@end

@implementation USBGadgetTransport

- (instancetype)init {
    self = [super init];
    if (self) {
        [self loadIOKitSymbols];
    }
    return self;
}

- (void)dealloc {
    [self deactivate];
    if (_iokitHandle) {
        dlclose(_iokitHandle);
        _iokitHandle = NULL;
    }
}

- (void)loadIOKitSymbols {
    if (_iokitHandle) return;
    _iokitHandle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (!_iokitHandle) return;

    _fnControllerCreate = (fn_IOUSBDeviceControllerCreate)dlsym(_iokitHandle, "IOUSBDeviceControllerCreate");
    _fnDescFromDefaults = (fn_IOUSBDeviceDescriptionCreateFromDefaults)dlsym(_iokitHandle, "IOUSBDeviceDescriptionCreateFromDefaults");
    _fnDescWithType = (fn_IOUSBDeviceDescriptionCreateWithType)dlsym(_iokitHandle, "IOUSBDeviceDescriptionCreateWithType");
    _fnSetDescription = (fn_IOUSBDeviceControllerSetDescription)dlsym(_iokitHandle, "IOUSBDeviceControllerSetDescription");
    _fnAppendInterface = (fn_IOUSBDeviceDescriptionAppendInterfaceToConfiguration)dlsym(_iokitHandle, "IOUSBDeviceDescriptionAppendInterfaceToConfiguration");

    _fnIOServiceMatching = (fn_IOServiceMatching)dlsym(_iokitHandle, "IOServiceMatching");
    _fnIOServiceGetMatchingService = (fn_IOServiceGetMatchingService)dlsym(_iokitHandle, "IOServiceGetMatchingService");
    _fnIOObjectRelease = (fn_IOObjectRelease)dlsym(_iokitHandle, "IOObjectRelease");
}

- (NSString *)runDiagnosticProbe {
    NSMutableString *log = [NSMutableString string];
    [log appendString:@"=== iBend USB Gadget Probe (iOS 15/16) ===\n"];
    [log appendFormat:@"UID/EUID: %d / %d\n", getuid(), geteuid()];

    [self loadIOKitSymbols];
    [log appendFormat:@"IOKit handle: %s\n", _iokitHandle ? "OK" : "MISSING"];
    [log appendFormat:@"IOUSBDeviceControllerCreate: %s\n", _fnControllerCreate ? "FOUND" : "MISSING"];
    [log appendFormat:@"IOUSBDeviceDescriptionCreateFromDefaults: %s\n", _fnDescFromDefaults ? "FOUND" : "MISSING"];
    [log appendFormat:@"IOUSBDeviceDescriptionCreateWithType: %s\n", _fnDescWithType ? "FOUND" : "MISSING"];
    [log appendFormat:@"IOUSBDeviceDescriptionAppendInterfaceToConfiguration: %s\n", _fnAppendInterface ? "FOUND" : "MISSING"];
    [log appendFormat:@"IOUSBDeviceControllerSetDescription: %s\n", _fnSetDescription ? "FOUND" : "MISSING"];

    NSArray<NSString *> *plistPaths = @[
        @"/System/Library/AppleUSBDevice/USBDeviceConfiguration.plist",
        @"/System/Library/PrivateFrameworks/USBDeviceConfigurator.framework/USBDeviceConfiguration.plist"
    ];
    BOOL foundPlist = NO;
    for (NSString *path in plistPaths) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
            foundPlist = YES;
            NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
            [log appendFormat:@"Config plist: %@ (keys: %@)\n", path, [[dict allKeys] componentsJoinedByString:@", "]];
        }
    }
    if (!foundPlist) {
        [log appendString:@"Config plist: not present/readable in standard paths\n"];
    }

    if (_fnIOServiceMatching && _fnIOServiceGetMatchingService && _fnIOObjectRelease) {
        ibend_io_object_t muxService = _fnIOServiceGetMatchingService(0, _fnIOServiceMatching("AppleUSBDeviceMux"));
        [log appendFormat:@"IORegistry AppleUSBDeviceMux: %s\n", muxService ? "PRESENT" : "NOT FOUND"];
        if (muxService) _fnIOObjectRelease(muxService);

        ibend_io_object_t ctrlService = _fnIOServiceGetMatchingService(0, _fnIOServiceMatching("IOUSBDeviceController"));
        [log appendFormat:@"IORegistry IOUSBDeviceController: %s\n", ctrlService ? "PRESENT" : "NOT FOUND"];
        if (ctrlService) _fnIOObjectRelease(ctrlService);
    }

    if (_fnControllerCreate) {
        IOUSBDeviceControllerRef ctrl = NULL;
        kern_return_t kr = _fnControllerCreate(kCFAllocatorDefault, &ctrl);
        [log appendFormat:@"IOUSBDeviceControllerCreate -> %@\n", FormatIOReturn(kr)];
        if (kr == KERN_SUCCESS && ctrl != NULL) {
            if (_fnDescFromDefaults && _fnAppendInterface) {
                IOUSBDeviceDescriptionRef desc = _fnDescFromDefaults(kCFAllocatorDefault);
                if (desc) {
                    int r1 = _fnAppendInterface(desc, 1, CFSTR("midi"));
                    int r2 = _fnAppendInterface(desc, 1, CFSTR("audio"));
                    [log appendFormat:@"AppendInterface('midi'): %d, ('audio'): %d\n", r1, r2];
                    CFRelease(desc);
                }
            }
            CFRelease(ctrl);
        } else {
            [log appendString:@"Note: 0xe00002c1 = kIOReturnNotPermitted (requires root/entitlement or kernel patch).\n"];
            [log appendString:@"Use USBMux mode + iBendBridge.exe on Windows for guaranteed <2ms USB MIDI.\n"];
        }
    }

    return log;
}

- (BOOL)attemptActivate {
    [self loadIOKitSymbols];
    if (!_fnControllerCreate || !_fnDescFromDefaults || !_fnAppendInterface || !_fnSetDescription) {
        self.isActive = NO;
        return NO;
    }

    IOUSBDeviceControllerRef ctrl = NULL;
    kern_return_t kr = _fnControllerCreate(kCFAllocatorDefault, &ctrl);
    if (kr != KERN_SUCCESS || !ctrl) {
        self.isActive = NO;
        return NO;
    }

    IOUSBDeviceDescriptionRef baseDesc = _fnDescFromDefaults(kCFAllocatorDefault);
    IOUSBDeviceDescriptionRef customDesc = _fnDescFromDefaults(kCFAllocatorDefault);
    if (!baseDesc || !customDesc) {
        if (baseDesc) CFRelease(baseDesc);
        if (customDesc) CFRelease(customDesc);
        CFRelease(ctrl);
        self.isActive = NO;
        return NO;
    }

    int appendRes = _fnAppendInterface(customDesc, 1, CFSTR("midi"));
    if (appendRes != 0) {
        CFRelease(baseDesc);
        CFRelease(customDesc);
        CFRelease(ctrl);
        self.isActive = NO;
        return NO;
    }

    kr = _fnSetDescription(ctrl, customDesc);
    CFRelease(customDesc);
    if (kr != KERN_SUCCESS) {
        CFRelease(baseDesc);
        CFRelease(ctrl);
        self.isActive = NO;
        return NO;
    }

    _controller = ctrl;
    _savedDesc = baseDesc;
    self.isActive = YES;
    return YES;
}

- (void)deactivate {
    if (_controller && _savedDesc && _fnSetDescription) {
        _fnSetDescription(_controller, _savedDesc);
    }
    if (_savedDesc) {
        CFRelease(_savedDesc);
        _savedDesc = NULL;
    }
    if (_controller) {
        CFRelease(_controller);
        _controller = NULL;
    }
    self.isActive = NO;
}

- (void)sendUSBMIDIPacket4:(const uint8_t[4])packet {
    (void)packet;
}

@end
