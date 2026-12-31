// The local date and time in the user's own format, which only the C library knows.
#define _POSIX_C_SOURCE 200809L
#define _DARWIN_C_SOURCE
#include <locale.h>
#include <stdint.h>
#include <time.h>
#ifdef __APPLE__
#include <xlocale.h>
#endif

// Writes the current local time in `format` and returns its length, 0 when it cannot be told.
int64_t mluva_words_now(const char *format, uint8_t *out, size_t size) {
    time_t now = time(NULL);
    struct tm local;
    if (localtime_r(&now, &local) == NULL) return 0;
    locale_t locale = newlocale(LC_TIME_MASK | LC_CTYPE_MASK, "", (locale_t)0);
    if (locale == (locale_t)0) return (int64_t)strftime((char *)out, size, format, &local);
    size_t length = strftime_l((char *)out, size, format, &local, locale);
    freelocale(locale);
    return (int64_t)length;
}
