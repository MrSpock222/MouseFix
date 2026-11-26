//
// MFPrivate.h
// Wrappers around undocumented macOS APIs.
//
// The knowledge about which private functions / CGEvent fields to use comes from
// Mac Mouse Fix by Noah Nuebling (https://github.com/noah-nuebling/mac-mouse-fix, MMF License).
// Every symbol is looked up with dlsym at runtime, so the app still launches if Apple removes one.
//

#ifndef MFPrivate_h
#define MFPrivate_h

#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// MARK: - Symbolic hot keys (CGS)

/// Reads the keyboard shortcut that macOS currently associates with a symbolic hot key (e.g. 32 = Mission Control).
bool MFSHKGetValue(int32_t shk, uint16_t *keyEquivalent, uint16_t *virtualKeyCode, uint32_t *modifiers);
bool MFSHKIsEnabled(int32_t shk);
void MFSHKSetEnabled(int32_t shk, bool enabled);
bool MFSHKSetValue(int32_t shk, uint16_t keyEquivalent, uint16_t virtualKeyCode, uint32_t modifiers);

// MARK: - IOHIDEvent

/// Opaque IOHIDEventRef (a CFType). Returned objects are +1 retained – release with MFHIDEventRelease.
typedef void *MFHIDEventRef;

MFHIDEventRef _Nullable MFHIDEventCreate(uint32_t type, uint64_t timestamp, uint32_t options);
void MFHIDEventSetInteger(MFHIDEventRef _Nonnull event, uint32_t field, long value);
void MFHIDEventSetDouble(MFHIDEventRef _Nonnull event, uint32_t field, double value);
void MFHIDEventAppend(MFHIDEventRef _Nonnull parent, MFHIDEventRef _Nonnull child);
void MFHIDEventRelease(MFHIDEventRef _Nullable event);

/// Attaches an IOHIDEvent to a CGEvent (needed for dock swipes on macOS 27+). Returns false if unavailable.
bool MFCGEventSetHIDEvent(CGEventRef _Nonnull cgEvent, MFHIDEventRef _Nonnull hidEvent);

/// True if the IOHIDEvent functions + SLEventSetIOHIDEvent could be resolved.
bool MFHIDEventAPIAvailable(void);

// MARK: - Spaces

/// Number of Spaces on the first managed display (0 if unknown).
int MFNumberOfSpaces(void);

// MARK: - Raw CGEvent field access (for undocumented field numbers)

void    MFCGEventSetInt(CGEventRef _Nonnull e, uint32_t field, int64_t value);
void    MFCGEventSetDouble(CGEventRef _Nonnull e, uint32_t field, double value);
int64_t MFCGEventGetInt(CGEventRef _Nonnull e, uint32_t field);
double  MFCGEventGetDouble(CGEventRef _Nonnull e, uint32_t field);

#ifdef __cplusplus
}
#endif

#endif /* MFPrivate_h */
