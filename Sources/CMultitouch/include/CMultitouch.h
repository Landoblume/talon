// Declarations for Apple's private MultitouchSupport framework. It is not a public API:
// the layout below is the one long used by trackpad utilities, and Apple can change it.
#ifndef CMULTITOUCH_H
#define CMULTITOUCH_H

#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>
#include <stdint.h>

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t pathIndex;
    int32_t state; // 3 = finger made contact, 4 = touching, 5 = lifting off
    int32_t fingerID;
    int32_t handID;
    MTVector normalized; // 0...1, x left to right, y bottom to top
    float zTotal;   // how much of the finger is on the glass
    float pressure; // about grams of force; needs a Force Touch trackpad
    float angle;
    float majorAxis;
    float minorAxis;
    MTVector absolute;
    int32_t field14;
    int32_t field15;
    float zDensity;
} MTTouch;

typedef void *MTDeviceRef;
typedef int (*MTContactCallbackFunction)(MTDeviceRef device, MTTouch *touches, int count,
                                         double timestamp, int frame);

CFMutableArrayRef MTDeviceCreateList(void);
void MTRegisterContactFrameCallback(MTDeviceRef device, MTContactCallbackFunction callback);
void MTDeviceStart(MTDeviceRef device, int mode);
void MTDeviceStop(MTDeviceRef device);
bool MTDeviceIsBuiltIn(MTDeviceRef device);
int32_t MTDeviceGetDeviceID(MTDeviceRef device, uint64_t *deviceID);

// The trackpad's haptic motor. Actuation ids: 1 weak click, 2 strong click, 3 buzz, 4 light tap,
// 5 medium tap, 6 strong tap, 15 soft thud, 16 strong thud. Feel varies by model.
CFTypeRef MTActuatorCreateFromDeviceID(uint64_t deviceID);
int32_t MTActuatorOpen(CFTypeRef actuator);
int32_t MTActuatorClose(CFTypeRef actuator);
int32_t MTActuatorActuate(CFTypeRef actuator, int32_t actuationID, uint32_t unknown1, float unknown2, float unknown3);

#endif
