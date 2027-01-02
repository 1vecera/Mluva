/* The HTTP methods that `speech/http.c` has no use for.
 *
 * That file is included for the layout of its handle, so that both always agree on it. Its functions get
 * other names here and are never called; the ones in use are those of `speech`. */
#define mluva_http_open copy_open
#define mluva_http_close copy_close
#define mluva_http_lines copy_lines
#define mluva_http_wait copy_wait
#define mluva_http_status copy_status
#define mluva_http_retry_after copy_retry_after
#define mluva_http_length copy_length
#define mluva_http_take copy_take
#include "../speech/http.c"

/* Give a request that has not started yet another method. Returns 1 when it has it. */
int32_t mluva_account_method(uint64_t handle, const uint8_t *name, size_t length) {
    struct mluva_http *http = (struct mluva_http *)(uintptr_t)handle;
    char method[16] = {0};
    if (length >= sizeof method) return 0;
    memcpy(method, name, length);
    return curl_easy_setopt(http->curl, CURLOPT_CUSTOMREQUEST, method) == CURLE_OK;
}
