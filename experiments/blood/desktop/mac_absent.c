/* `mac.m` where there is no Mac: no word is known and no screen is described. */
#include <stddef.h>
#include <stdint.h>

int32_t mluva_desktop_word(const uint8_t *line, size_t length) {
    (void)line, (void)length;
    return -1;
}

int32_t mluva_desktop_screen(float *out, size_t length) {
    (void)out, (void)length;
    return 0;
}
