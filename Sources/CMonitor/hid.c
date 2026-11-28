#include "CMonitor.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/hidsystem/IOHIDEventSystemClient.h>
#include <math.h>
#include <string.h>

// Private IOKit symbols (exported, undocumented).
typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
extern IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef, int64_t, int32_t, int64_t);
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

#define kIOHIDEventTypeTemperature 15
#define IOHIDEventFieldBase(type) ((type) << 16)

static IOHIDEventSystemClientRef g_client = NULL;
static CFArrayRef g_services = NULL; // the sensor set doesn't change at runtime

static bool ensure_services(void) {
    if (g_services) return true;
    if (!g_client) {
        g_client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (!g_client) return false;
        int page = 0xff00, usage = 5; // Apple vendor page, temperature sensors
        CFNumberRef p = CFNumberCreate(NULL, kCFNumberIntType, &page);
        CFNumberRef u = CFNumberCreate(NULL, kCFNumberIntType, &usage);
        const void *keys[] = {CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage")};
        const void *vals[] = {p, u};
        CFDictionaryRef m = CFDictionaryCreate(NULL, keys, vals, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        IOHIDEventSystemClientSetMatching(g_client, m);
        CFRelease(m); CFRelease(p); CFRelease(u);
    }
    g_services = IOHIDEventSystemClientCopyServices(g_client);
    return g_services != NULL;
}

int cm_hid_sensor_count(void) {
    return ensure_services() ? (int)CFArrayGetCount(g_services) : 0;
}

bool cm_hid_sensor_name(int index, char *out, int len) {
    if (!ensure_services() || index < 0 || index >= CFArrayGetCount(g_services)) return false;
    IOHIDServiceClientRef s = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(g_services, index);
    CFStringRef name = IOHIDServiceClientCopyProperty(s, CFSTR("Product"));
    out[0] = 0;
    if (!name) return false;
    bool ok = CFStringGetCString(name, out, len, kCFStringEncodingUTF8);
    CFRelease(name);
    return ok;
}

double cm_hid_read(int index) {
    if (!ensure_services() || index < 0 || index >= CFArrayGetCount(g_services)) return NAN;
    IOHIDServiceClientRef s = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(g_services, index);
    IOHIDEventRef ev = IOHIDServiceClientCopyEvent(s, kIOHIDEventTypeTemperature, 0, 0);
    if (!ev) return NAN;
    double v = IOHIDEventGetFloatValue(ev, IOHIDEventFieldBase(kIOHIDEventTypeTemperature));
    CFRelease(ev);
    return (v > -40 && v < 150) ? v : NAN;
}
