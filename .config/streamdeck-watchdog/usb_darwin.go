package main

/*
#cgo LDFLAGS: -framework IOKit -framework CoreFoundation
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>
#include <stdlib.h>

static io_service_t findDeck(const char *serial) {
    CFMutableDictionaryRef match = IOServiceMatching("IOUSBHostDevice");
    if (!match) return 0;
    CFStringRef sn = CFStringCreateWithCString(NULL, serial, kCFStringEncodingUTF8);
    int vendor = 0xfd9, product = 0x84;
    CFNumberRef vid = CFNumberCreate(NULL, kCFNumberIntType, &vendor);
    CFNumberRef pid = CFNumberCreate(NULL, kCFNumberIntType, &product);
    const void *keys[] = { CFSTR("USB Serial Number"), CFSTR("idVendor"), CFSTR("idProduct") };
    const void *values[] = { sn, vid, pid };
    CFDictionaryRef props = CFDictionaryCreate(NULL, keys, values, 3,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(match, CFSTR(kIOPropertyMatchKey), props);
    io_service_t dev = IOServiceGetMatchingService(0, match);
    CFRelease(props);
    CFRelease(sn);
    CFRelease(vid);
    CFRelease(pid);
    return dev;
}

static IOReturn cycle(io_service_t dev) {
    IOCFPlugInInterface **plugin = NULL;
    IOUSBDeviceInterface **usb = NULL;
    SInt32 score;
    IOReturn r = IOCreatePlugInInterfaceForService(dev, kIOUSBDeviceUserClientTypeID,
        kIOCFPlugInInterfaceID, &plugin, &score);
    if (r) return r;
    r = (*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID), (void**)&usb);
    (*plugin)->Release(plugin);
    if (r) return r;
    r = (*usb)->USBDeviceOpen(usb);
    if (!r) {
        r = (*usb)->USBDeviceReEnumerate(usb, 0);
        (*usb)->USBDeviceClose(usb);
    }
    (*usb)->Release(usb);
    return r;
}
*/
import "C"
import (
	"fmt"
	"unsafe"
)

func find(serial string) C.io_service_t {
	p := C.CString(serial)
	defer C.free(unsafe.Pointer(p))
	return C.findDeck(p)
}

func present(serial string) bool {
	d := find(serial)
	if d == 0 {
		return false
	}
	C.IOObjectRelease(d)
	return true
}

func reset(serial string) error {
	d := find(serial)
	if d == 0 {
		return fmt.Errorf("device disappeared")
	}
	defer C.IOObjectRelease(d)
	if r := C.cycle(d); r != 0 {
		return fmt.Errorf("USB reset failed: %#x", uint32(r))
	}
	return nil
}

func docked(name string) bool {
	p := C.CString(name)
	defer C.free(unsafe.Pointer(p))
	hub := C.IOServiceGetMatchingService(0, C.CFDictionaryRef(C.IOServiceNameMatching(p)))
	if hub == 0 {
		return false
	}
	C.IOObjectRelease(hub)
	return true
}
