#include <mach/mach_time.h>
#include <mbedtls/platform_time.h>
mbedtls_ms_time_t mbedtls_ms_time(void) {
    mach_timebase_info_data_t base;
    mach_timebase_info(&base);
    uint64_t ticks=mach_absolute_time();
    return (mbedtls_ms_time_t)((ticks/base.denom*base.numer+
        (ticks%base.denom)*base.numer/base.denom)/1000000);
}
