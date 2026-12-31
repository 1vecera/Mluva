// Dates and times on the local clock in the user's own format, which only the C library knows.
#define _POSIX_C_SOURCE 200809L
#define _DARWIN_C_SOURCE
#include <locale.h>
#include <stdint.h>
#include <time.h>
#ifdef __APPLE__
#include <xlocale.h>
#endif

// Writes the moment `seconds` after 1970, or now when it is negative, in `format` on the local clock, and returns the
// length, 0 when it cannot be told. `own` takes the names of days and months from the user's language.
int64_t mluva_words_moment(int64_t seconds, int32_t own, const char *format, uint8_t *out, size_t size) {
    time_t now = seconds < 0 ? time(NULL) : (time_t)seconds;
    struct tm local;
    if (localtime_r(&now, &local) == NULL) return 0;
    if (!own) return (int64_t)strftime((char *)out, size, format, &local);
    locale_t locale = newlocale(LC_TIME_MASK | LC_CTYPE_MASK, "", (locale_t)0);
    if (locale == (locale_t)0) return (int64_t)strftime((char *)out, size, format, &local);
    size_t length = strftime_l((char *)out, size, format, &local, locale);
    freelocale(locale);
    return (int64_t)length;
}
