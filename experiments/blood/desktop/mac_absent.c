/* `mac.m` where there is no Mac: no word is known, nothing is there and nothing is allowed. */
#include <stddef.h>
#include <stdint.h>

#define NONE(type, name, value, ...) type mluva_desktop_##name(__VA_ARGS__) { return value; }
#pragma GCC diagnostic ignored "-Wunused-parameter"

NONE(int32_t, word, -1, const uint8_t *line, size_t length)
NONE(int32_t, screen, 0, float *out, size_t length)
NONE(int64_t, look, 0, int64_t *facts, size_t count, uint8_t *out, size_t room)
NONE(int64_t, caret, -1, int64_t place)
NONE(int32_t, same, 0, int64_t a, int64_t b)
NONE(int32_t, press, 0, void)
NONE(int64_t, hand, 0, double *now, size_t count, uint8_t *out, size_t room)
NONE(int64_t, screens, 0, uint8_t *out, size_t room)
NONE(int64_t, windows, 0, uint8_t *out, size_t room)
NONE(int64_t, picture, 0, uint32_t display, uint32_t width, uint32_t height, uint8_t *out, size_t room)
NONE(int32_t, allowed, 0, int32_t what, int32_t wish)
NONE(int32_t, forward, 0, void)
NONE(int32_t, menu, 0, const uint8_t *text, size_t length, int32_t recording, int32_t ring)
NONE(int64_t, picked, 0, uint8_t *out, size_t room)
