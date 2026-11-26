//
// MFPrivate.c
// See MFPrivate.h
//

#include "MFPrivate.h"
#include <dlfcn.h>
#include <pthread.h>
#include <CoreFoundation/CoreFoundation.h>

// MARK: - Symbol resolution

typedef CGError (*CGSGetSymbolicHotKeyValue_t)(int32_t, uint16_t *, uint16_t *, uint32_t *);
typedef bool    (*CGSIsSymbolicHotKeyEnabled_t)(int32_t);
typedef CGError (*CGSSetSymbolicHotKeyEnabled_t)(int32_t, bool);
typedef CGError (*CGSSetSymbolicHotKeyValue_t)(int32_t, uint16_t, uint16_t, uint32_t);

typedef void *(*IOHIDEventCreate_t)(CFAllocatorRef, uint32_t, uint64_t, uint32_t);
typedef void  (*IOHIDEventSetIntegerValue_t)(void *, uint32_t, long);
typedef void  (*IOHIDEventSetDoubleValue_t)(void *, uint32_t, double);
typedef void  (*IOHIDEventAppendEvent_t)(void *, void *, uint32_t);
typedef void  (*SLEventSetIOHIDEvent_t)(CGEventRef, void *);

static CGSGetSymbolicHotKeyValue_t   p_getSHK;
static CGSIsSymbolicHotKeyEnabled_t  p_isSHKEnabled;
static CGSSetSymbolicHotKeyEnabled_t p_setSHKEnabled;
static CGSSetSymbolicHotKeyValue_t   p_setSHK;

static IOHIDEventCreate_t          p_hidCreate;
static IOHIDEventSetIntegerValue_t p_hidSetInt;
static IOHIDEventSetDoubleValue_t  p_hidSetDouble;
static IOHIDEventAppendEvent_t     p_hidAppend;
static SLEventSetIOHIDEvent_t      p_slSetHID;

static pthread_once_t _once = PTHREAD_ONCE_INIT;

static void resolveSymbols(void) {
    dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY);
    dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY);

    p_getSHK        = (CGSGetSymbolicHotKeyValue_t)  dlsym(RTLD_DEFAULT, "CGSGetSymbolicHotKeyValue");
    p_isSHKEnabled  = (CGSIsSymbolicHotKeyEnabled_t) dlsym(RTLD_DEFAULT, "CGSIsSymbolicHotKeyEnabled");
    p_setSHKEnabled = (CGSSetSymbolicHotKeyEnabled_t)dlsym(RTLD_DEFAULT, "CGSSetSymbolicHotKeyEnabled");
    p_setSHK        = (CGSSetSymbolicHotKeyValue_t)  dlsym(RTLD_DEFAULT, "CGSSetSymbolicHotKeyValue");

    p_hidCreate     = (IOHIDEventCreate_t)         dlsym(RTLD_DEFAULT, "IOHIDEventCreate");
    p_hidSetInt     = (IOHIDEventSetIntegerValue_t)dlsym(RTLD_DEFAULT, "IOHIDEventSetIntegerValue");
    p_hidSetDouble  = (IOHIDEventSetDoubleValue_t) dlsym(RTLD_DEFAULT, "IOHIDEventSetDoubleValue");
    p_hidAppend     = (IOHIDEventAppendEvent_t)    dlsym(RTLD_DEFAULT, "IOHIDEventAppendEvent");
    p_slSetHID      = (SLEventSetIOHIDEvent_t)     dlsym(RTLD_DEFAULT, "SLEventSetIOHIDEvent");
}

static inline void ensureResolved(void) { pthread_once(&_once, resolveSymbols); }

// MARK: - Symbolic hot keys

bool MFSHKGetValue(int32_t shk, uint16_t *keyEquivalent, uint16_t *virtualKeyCode, uint32_t *modifiers) {
    ensureResolved();
    if (!p_getSHK) return false;
    return p_getSHK(shk, keyEquivalent, virtualKeyCode, modifiers) == kCGErrorSuccess;
}

bool MFSHKIsEnabled(int32_t shk) {
    ensureResolved();
    return p_isSHKEnabled ? p_isSHKEnabled(shk) : false;
}

void MFSHKSetEnabled(int32_t shk, bool enabled) {
    ensureResolved();
    if (p_setSHKEnabled) p_setSHKEnabled(shk, enabled);
}

bool MFSHKSetValue(int32_t shk, uint16_t keyEquivalent, uint16_t virtualKeyCode, uint32_t modifiers) {
    ensureResolved();
    if (!p_setSHK) return false;
    return p_setSHK(shk, keyEquivalent, virtualKeyCode, modifiers) == kCGErrorSuccess;
}

// MARK: - IOHIDEvent

MFHIDEventRef MFHIDEventCreate(uint32_t type, uint64_t timestamp, uint32_t options) {
    ensureResolved();
    if (!p_hidCreate) return NULL;
    return p_hidCreate(kCFAllocatorDefault, type, timestamp, options);
}

void MFHIDEventSetInteger(MFHIDEventRef event, uint32_t field, long value) {
    ensureResolved();
    if (p_hidSetInt && event) p_hidSetInt(event, field, value);
}

void MFHIDEventSetDouble(MFHIDEventRef event, uint32_t field, double value) {
    ensureResolved();
    if (p_hidSetDouble && event) p_hidSetDouble(event, field, value);
}

void MFHIDEventAppend(MFHIDEventRef parent, MFHIDEventRef child) {
    ensureResolved();
    if (p_hidAppend && parent && child) p_hidAppend(parent, child, 0);
}

void MFHIDEventRelease(MFHIDEventRef event) {
    if (event) CFRelease((CFTypeRef)event);
}

bool MFCGEventSetHIDEvent(CGEventRef cgEvent, MFHIDEventRef hidEvent) {
    ensureResolved();
    if (!p_slSetHID || !cgEvent || !hidEvent) return false;
    p_slSetHID(cgEvent, hidEvent);
    return true;
}

bool MFHIDEventAPIAvailable(void) {
    ensureResolved();
    return p_hidCreate && p_hidSetInt && p_hidSetDouble && p_hidAppend && p_slSetHID;
}

// MARK: - Spaces

typedef int        (*CGSMainConnectionID_t)(void);
typedef CFArrayRef (*CGSCopyManagedDisplaySpaces_t)(int);

int MFNumberOfSpaces(void) {
    ensureResolved();
    static CGSMainConnectionID_t p_cid;
    static CGSCopyManagedDisplaySpaces_t p_copySpaces;
    if (!p_cid)       p_cid = (CGSMainConnectionID_t)dlsym(RTLD_DEFAULT, "CGSMainConnectionID");
    if (!p_copySpaces) p_copySpaces = (CGSCopyManagedDisplaySpaces_t)dlsym(RTLD_DEFAULT, "CGSCopyManagedDisplaySpaces");
    if (!p_cid || !p_copySpaces) return 0;

    CFArrayRef displays = p_copySpaces(p_cid());
    if (!displays) return 0;
    int result = 0;
    if (CFArrayGetCount(displays) > 0) {
        CFDictionaryRef display = CFArrayGetValueAtIndex(displays, 0);
        if (display && CFGetTypeID(display) == CFDictionaryGetTypeID()) {
            CFArrayRef spaces = CFDictionaryGetValue(display, CFSTR("Spaces"));
            if (spaces && CFGetTypeID(spaces) == CFArrayGetTypeID()) result = (int)CFArrayGetCount(spaces);
        }
    }
    CFRelease(displays);
    return result;
}

// MARK: - Raw CGEvent field access

void MFCGEventSetInt(CGEventRef e, uint32_t field, int64_t value) {
    CGEventSetIntegerValueField(e, (CGEventField)field, value);
}

void MFCGEventSetDouble(CGEventRef e, uint32_t field, double value) {
    CGEventSetDoubleValueField(e, (CGEventField)field, value);
}

int64_t MFCGEventGetInt(CGEventRef e, uint32_t field) {
    return CGEventGetIntegerValueField(e, (CGEventField)field);
}

double MFCGEventGetDouble(CGEventRef e, uint32_t field) {
    return CGEventGetDoubleValueField(e, (CGEventField)field);
}
