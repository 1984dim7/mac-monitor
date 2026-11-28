#ifndef CMONITOR_H
#define CMONITOR_H

#include <stdint.h>
#include <stdbool.h>

// ---- HID temperature sensors (no root needed) ----
// Each read costs ~1 ms (the PMU samples on demand), so callers read only what they show.

/// Number of temperature sensors (service list is cached on first call).
int cm_hid_sensor_count(void);
/// Copies the sensor's product name into `out`.
bool cm_hid_sensor_name(int index, char *out, int len);
/// Current temperature in °C, or NAN when unavailable / implausible.
double cm_hid_read(int index);

// ---- SMC ----
bool cm_smc_open(void);
void cm_smc_close(void);
/// Reads a numeric SMC key (flt, ui8/16/32, sp78, fpe2...). Returns false if missing.
bool cm_smc_read_number(const char key[4], double *out);
/// Number of keys in SMC, and key name by index (for probing).
int cm_smc_key_count(void);
bool cm_smc_key_at(int index, char out_key[5], char out_type[5]);

// ---- NVMe SMART ----
typedef struct {
    uint8_t critical_warning;
    double temperature_c;
    uint8_t available_spare;
    uint8_t spare_threshold;
    uint8_t percentage_used;
    uint64_t data_units_read;
    uint64_t data_units_written;
    uint64_t host_reads;
    uint64_t host_writes;
    uint64_t power_cycles;
    uint64_t power_on_hours;
    uint64_t unsafe_shutdowns;
    uint64_t media_errors;
    uint64_t error_log_entries;
} cm_nvme_smart;

bool cm_nvme_read_smart(cm_nvme_smart *out);

#endif
