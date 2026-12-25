THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64
TARGET := iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = iBend

iBend_FILES = \
	src/main.m \
	src/AppDelegate.m \
	src/PitchBendViewController.m \
	src/PitchBendWheelView.m \
	src/MIDIEngine.m \
	src/USBMuxTransport.m \
	src/CoreMIDITransport.m \
	src/USBGadgetTransport.m

iBend_RESOURCE_DIRS = Resources
iBend_FRAMEWORKS = UIKit Foundation CoreGraphics CoreMIDI QuartzCore
iBend_CFLAGS = -fobjc-arc -O3 -Isrc -Wno-deprecated-declarations
iBend_CODESIGN_FLAGS = -Sentitlements.plist
iBend_INSTALL_PATH = /Applications

TOOL_NAME = ibend-usb-probe

ibend-usb-probe_FILES = tools/ibend_usb_probe.m src/USBGadgetTransport.m
ibend-usb-probe_FRAMEWORKS = Foundation
ibend-usb-probe_CFLAGS = -fobjc-arc -O2 -Isrc -Wno-deprecated-declarations
ibend-usb-probe_CODESIGN_FLAGS = -Sentitlements.plist
ibend-usb-probe_INSTALL_PATH = /usr/bin

include $(THEOS_MAKE_PATH)/application.mk
include $(THEOS_MAKE_PATH)/tool.mk
