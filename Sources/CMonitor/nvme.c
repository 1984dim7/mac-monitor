#include "CMonitor.h"
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <string.h>

// Private NVMe SMART user client (same one smartmontools uses).
#define kIONVMeSMARTUserClientTypeID CFUUIDGetConstantUUIDWithBytes(NULL, \
    0xAA, 0x0F, 0xA6, 0xF9, 0xC2, 0xD6, 0x45, 0x7F, 0xB1, 0x0B, 0x59, 0xA1, 0x32, 0x53, 0x29, 0x2F)
#define kIONVMeSMARTInterfaceID CFUUIDGetConstantUUIDWithBytes(NULL, \
    0xCC, 0xD1, 0xDB, 0x19, 0xFD, 0x9A, 0x4D, 0xAF, 0xBF, 0x95, 0x12, 0x45, 0x4B, 0x23, 0x0A, 0xB6)

typedef struct IONVMeSMARTInterface {
    IUNKNOWN_C_GUTS;
    UInt16 version;
    UInt16 revision;
    IOReturn (*SMARTReadData)(void *interface, void *smartLog512);
    IOReturn (*GetIdentifyData)(void *interface, void *identify4096, unsigned int ns);
    IOReturn (*GetFieldCounters)(void *interface, char *counters);
    IOReturn (*ScheduleBGRefresh)(void *interface);
    IOReturn (*GetLogPage)(void *interface, void *data, unsigned int page, unsigned int numDWords);
} IONVMeSMARTInterface;

static uint64_t le64(const uint8_t *p) {
    uint64_t v = 0;
    for (int i = 7; i >= 0; i--) v = (v << 8) | p[i];
    return v;
}

bool cm_nvme_read_smart(cm_nvme_smart *out) {
    CFMutableDictionaryRef match = IOServiceMatching("IOService");
    CFMutableDictionaryRef props = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(props, CFSTR("NVMe SMART Capable"), kCFBooleanTrue);
    CFDictionarySetValue(match, CFSTR(kIOPropertyMatchKey), props);
    CFRelease(props);
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, match);
    if (!svc) return false;

    IOCFPlugInInterface **plugin = NULL;
    SInt32 score = 0;
    bool ok = false;
    if (IOCreatePlugInInterfaceForService(svc, kIONVMeSMARTUserClientTypeID, kIOCFPlugInInterfaceID, &plugin, &score) == kIOReturnSuccess && plugin) {
        IONVMeSMARTInterface **smart = NULL;
        if ((*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(kIONVMeSMARTInterfaceID), (LPVOID *)&smart) == S_OK && smart) {
            uint8_t log[512] = {0};
            if ((*smart)->SMARTReadData(smart, log) == kIOReturnSuccess) {
                out->critical_warning = log[0];
                out->temperature_c = (double)((uint16_t)(log[1] | (log[2] << 8))) - 273.15;
                out->available_spare = log[3];
                out->spare_threshold = log[4];
                out->percentage_used = log[5];
                out->data_units_read = le64(log + 32);
                out->data_units_written = le64(log + 48);
                out->host_reads = le64(log + 64);
                out->host_writes = le64(log + 80);
                out->power_cycles = le64(log + 112);
                out->power_on_hours = le64(log + 128);
                out->unsafe_shutdowns = le64(log + 144);
                out->media_errors = le64(log + 160);
                out->error_log_entries = le64(log + 176);
                ok = true;
            }
            (*smart)->Release(smart);
        }
        IODestroyPlugInInterface(plugin);
    }
    IOObjectRelease(svc);
    return ok;
}
