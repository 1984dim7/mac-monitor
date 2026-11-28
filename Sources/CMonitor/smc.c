#include "CMonitor.h"
#include <IOKit/IOKitLib.h>
#include <string.h>

#define KERNEL_INDEX_SMC 2
#define SMC_CMD_READ_BYTES 5
#define SMC_CMD_READ_INDEX 8
#define SMC_CMD_READ_KEYINFO 9

typedef struct { char major, minor, build, reserved[1]; uint16_t release; } smc_vers_t;
typedef struct { uint16_t version, length; uint32_t cpuPLimit, gpuPLimit, memPLimit; } smc_plimit_t;
typedef struct { uint32_t dataSize; uint32_t dataType; char dataAttributes; } smc_keyinfo_t;
typedef struct {
    uint32_t key;
    smc_vers_t vers;
    smc_plimit_t pLimitData;
    smc_keyinfo_t keyInfo;
    char result, status, data8;
    uint32_t data32;
    unsigned char bytes[32];
} smc_data_t;

static io_connect_t g_conn = 0;

static uint32_t str_to_u32(const char *s) {
    return ((uint32_t)(uint8_t)s[0] << 24) | ((uint32_t)(uint8_t)s[1] << 16) |
           ((uint32_t)(uint8_t)s[2] << 8) | (uint32_t)(uint8_t)s[3];
}
static void u32_to_str(uint32_t v, char out[5]) {
    out[0] = (char)(v >> 24); out[1] = (char)(v >> 16); out[2] = (char)(v >> 8); out[3] = (char)v; out[4] = 0;
}

bool cm_smc_open(void) {
    if (g_conn) return true;
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return false;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &g_conn);
    IOObjectRelease(svc);
    if (kr != KERN_SUCCESS) { g_conn = 0; return false; }
    return true;
}

void cm_smc_close(void) {
    if (g_conn) { IOServiceClose(g_conn); g_conn = 0; }
}

static bool smc_call(smc_data_t *in, smc_data_t *out) {
    size_t outSize = sizeof(smc_data_t);
    return IOConnectCallStructMethod(g_conn, KERNEL_INDEX_SMC, in, sizeof(smc_data_t), out, &outSize) == KERN_SUCCESS;
}

// Key info never changes, so cache it and halve the calls per read.
#define INFO_CACHE 64
static struct { uint32_t key; smc_keyinfo_t info; } g_info[INFO_CACHE];
static int g_info_n = 0;

static bool smc_keyinfo(uint32_t key, smc_keyinfo_t *info) {
    for (int i = 0; i < g_info_n; i++) if (g_info[i].key == key) { *info = g_info[i].info; return true; }
    smc_data_t in = {0}, out = {0};
    in.key = key;
    in.data8 = SMC_CMD_READ_KEYINFO;
    if (!smc_call(&in, &out) || out.result != 0) return false;
    *info = out.keyInfo;
    if (g_info_n < INFO_CACHE) { g_info[g_info_n].key = key; g_info[g_info_n].info = out.keyInfo; g_info_n++; }
    return true;
}

static bool smc_read(uint32_t key, smc_keyinfo_t *info, unsigned char bytes[32]) {
    if (!cm_smc_open()) return false;
    if (!smc_keyinfo(key, info)) return false;
    smc_data_t in = {0}, out = {0};
    in.key = key;
    in.keyInfo.dataSize = info->dataSize;
    in.data8 = SMC_CMD_READ_BYTES;
    if (!smc_call(&in, &out) || out.result != 0) return false;
    memcpy(bytes, out.bytes, 32);
    return true;
}

bool cm_smc_read_number(const char key[4], double *out) {
    smc_keyinfo_t info; unsigned char b[32];
    if (!smc_read(str_to_u32(key), &info, b)) return false;
    char t[5]; u32_to_str(info.dataType, t);
    if (!strcmp(t, "flt ") && info.dataSize == 4) { float f; memcpy(&f, b, 4); *out = f; return true; }
    if (!strcmp(t, "ui8 ")) { *out = b[0]; return true; }
    if (!strcmp(t, "ui16")) { *out = (b[0] << 8) | b[1]; return true; }
    if (!strcmp(t, "ui32")) { *out = (double)(((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | b[3]); return true; }
    if (!strcmp(t, "sp78")) { *out = (int16_t)((b[0] << 8) | b[1]) / 256.0; return true; }
    if (!strcmp(t, "fpe2")) { *out = ((b[0] << 8) | b[1]) / 4.0; return true; }
    return false;
}

int cm_smc_key_count(void) {
    double v;
    return cm_smc_read_number("#KEY", &v) ? (int)v : 0;
}

bool cm_smc_key_at(int index, char out_key[5], char out_type[5]) {
    if (!cm_smc_open()) return false;
    smc_data_t in = {0}, out = {0};
    in.data8 = SMC_CMD_READ_INDEX;
    in.data32 = (uint32_t)index;
    if (!smc_call(&in, &out) || out.result != 0) return false;
    u32_to_str(out.key, out_key);
    smc_keyinfo_t info; unsigned char b[32];
    if (!smc_read(out.key, &info, b)) { strcpy(out_type, "????"); return true; }
    u32_to_str(info.dataType, out_type);
    return true;
}
