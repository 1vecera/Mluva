/* One HTTP exchange over the system's libcurl, for `speech.Socket`.
 *
 * The caller waits in short steps with mluva_http_wait, so stopping an exchange from another thread
 * only means that the owner looks at a flag between two steps and closes the handle. One handle
 * belongs to one thread at a time. Nothing here logs, and headers are wiped before they are freed. */
#define _GNU_SOURCE
#define __STDC_WANT_LIB_EXT1__ 1 /* memset_s on a Mac */
#include <curl/curl.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#ifdef __APPLE__
#define explicit_bzero(at, size) memset_s(at, size, 0, size)
#endif

struct mluva_http {
    CURLM *multi;
    CURL *curl;
    struct curl_slist *headers;
    char *body;
    size_t length;
    size_t capacity;
    size_t limit;
    int done;
    CURLcode result;
};

/* An answer that is not a success is known from its status; its text is never read. */
static size_t on_header(char *line, size_t size, size_t count, void *owner) {
    struct mluva_http *http = owner;
    long status = 0;
    size_t length = size * count;
    if (length <= 2 && (line[0] == '\r' || line[0] == '\n')) {
        curl_easy_getinfo(http->curl, CURLINFO_RESPONSE_CODE, &status);
        if (status >= 300) return 0;
    }
    return length;
}

static size_t on_body(char *piece, size_t size, size_t count, void *owner) {
    struct mluva_http *http = owner;
    size_t received = size * count;
    if (received > http->limit - http->length) return 0;
    if (http->length + received > http->capacity) {
        size_t capacity = (http->length + received) * 2;
        char *grown = realloc(http->body, capacity);
        if (!grown) return 0;
        http->body = grown;
        http->capacity = capacity;
    }
    memcpy(http->body + http->length, piece, received);
    http->length += received;
    return received;
}

void mluva_http_close(uint64_t handle) {
    struct mluva_http *http = (struct mluva_http *)(uintptr_t)handle;
    if (!http) return;
    if (http->multi && http->curl) curl_multi_remove_handle(http->multi, http->curl);
    if (http->curl) curl_easy_cleanup(http->curl);
    if (http->multi) curl_multi_cleanup(http->multi);
    for (struct curl_slist *one = http->headers; one; one = one->next)
        explicit_bzero(one->data, strlen(one->data));
    curl_slist_free_all(http->headers);
    free(http->body);
    free(http);
}

/* Add each line of `lines` to `list` as one header. `websocket.c` uses it too. */
int mluva_http_lines(struct curl_slist **list, const uint8_t *lines, size_t length) {
    size_t start = 0;
    for (size_t at = 0; at <= length; at++) {
        if (at < length && lines[at] != '\n') continue;
        if (at > start) {
            char *line = strndup((const char *)lines + start, at - start);
            struct curl_slist *longer = line ? curl_slist_append(*list, line) : NULL;
            if (line) explicit_bzero(line, at - start);
            free(line);
            if (!longer) return 0;
            *list = longer;
        }
        start = at + 1;
    }
    return 1;
}

/* An upload starts at once instead of asking the service first. */
static int add_headers(struct mluva_http *http, const uint8_t *lines, size_t length) {
    http->headers = curl_slist_append(NULL, "Expect:");
    return http->headers && mluva_http_lines(&http->headers, lines, length);
}

/* Start a POST of `body`, or a GET when it is empty. The exchange fails when connecting takes
 * `quiet_s` seconds or nothing moves for that long. Returns 0 when it could not be set up. */
uint64_t mluva_http_open(const uint8_t *url, size_t url_length, const uint8_t *headers,
                         size_t headers_length, const uint8_t *body, size_t body_length,
                         uint64_t limit, int32_t quiet_s) {
    _Static_assert(sizeof(size_t) == sizeof(uint64_t), "64-bit only");
    struct mluva_http *http = calloc(1, sizeof *http);
    char *address = strndup((const char *)url, url_length);
    const char *roots = getenv("SSL_CERT_FILE");
    CURLcode set = CURLE_OUT_OF_MEMORY;
    if (http && address && add_headers(http, headers, headers_length) &&
        (http->curl = curl_easy_init()) && (http->multi = curl_multi_init())) {
        CURL *curl = http->curl;
        http->limit = limit;
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, http->headers);
        curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(curl, CURLOPT_QUICK_EXIT, 1L);
        curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, (long)quiet_s);
        curl_easy_setopt(curl, CURLOPT_LOW_SPEED_LIMIT, 1L);
        curl_easy_setopt(curl, CURLOPT_LOW_SPEED_TIME, (long)quiet_s);
        curl_easy_setopt(curl, CURLOPT_SUPPRESS_CONNECT_HEADERS, 1L);
        curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, on_header);
        curl_easy_setopt(curl, CURLOPT_HEADERDATA, http);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, on_body);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, http);
        set = curl_easy_setopt(curl, CURLOPT_URL, address);
        if (!set) set = curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, "http,https");
        /* Sound for a server on this computer must not pass a system proxy. */
        if (!set) set = curl_easy_setopt(curl, CURLOPT_NOPROXY, "127.0.0.1,localhost,::1");
        if (!set) set = curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 0L);
        if (!set) set = curl_easy_setopt(curl, CURLOPT_SSL_VERIFYPEER, 1L);
        if (!set) set = curl_easy_setopt(curl, CURLOPT_SSL_VERIFYHOST, 2L);
        /* The usual way to name another set of trusted authorities, as the present app allows. */
        if (!set && roots && *roots) set = curl_easy_setopt(curl, CURLOPT_CAINFO, roots);
        if (!set && body_length) {
            set = curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE_LARGE, (curl_off_t)body_length);
            if (!set) set = curl_easy_setopt(curl, CURLOPT_COPYPOSTFIELDS, (const char *)body);
        }
        if (!set && curl_multi_add_handle(http->multi, curl) != CURLM_OK) set = CURLE_FAILED_INIT;
    }
    free(address);
    if (set == CURLE_OK) return (uint64_t)(uintptr_t)http;
    mluva_http_close((uint64_t)(uintptr_t)http);
    return 0;
}

/* Go on for up to `timeout_ms`. Returns 1 when the exchange has ended, well or badly. */
int32_t mluva_http_wait(uint64_t handle, int32_t timeout_ms) {
    struct mluva_http *http = (struct mluva_http *)(uintptr_t)handle;
    int running = 0, left = 0;
    CURLMcode code = curl_multi_perform(http->multi, &running);
    if (code == CURLM_OK && running) {
        code = curl_multi_poll(http->multi, NULL, 0, timeout_ms, NULL);
        if (code == CURLM_OK) code = curl_multi_perform(http->multi, &running);
    }
    for (CURLMsg *message; (message = curl_multi_info_read(http->multi, &left));) {
        if (message->msg != CURLMSG_DONE) continue;
        http->done = 1;
        http->result = message->data.result;
    }
    if (code != CURLM_OK && !http->done) {
        http->done = 1;
        http->result = CURLE_RECV_ERROR;
    }
    return http->done;
}

/* The HTTP status, or 0 when no answer came. */
int32_t mluva_http_status(uint64_t handle) {
    struct mluva_http *http = (struct mluva_http *)(uintptr_t)handle;
    long status = 0;
    curl_easy_getinfo(http->curl, CURLINFO_RESPONSE_CODE, &status);
    return (int32_t)status;
}

/* The seconds of a `Retry-After` header, or -1 without a usable one. */
int64_t mluva_http_retry_after(uint64_t handle) {
    struct mluva_http *http = (struct mluva_http *)(uintptr_t)handle;
    struct curl_header *header = NULL;
    if (curl_easy_header(http->curl, "Retry-After", 0, CURLH_HEADER, -1, &header) != CURLHE_OK ||
        !*header->value)
        return -1;
    int64_t seconds = 0;
    for (const char *digit = header->value; *digit; digit++) {
        if (*digit < '0' || *digit > '9') return -1;
        if (seconds < 1000000) seconds = seconds * 10 + (*digit - '0');
    }
    return seconds;
}

/* The length of the whole body, or -1 when it was cut off or larger than the limit. */
int64_t mluva_http_length(uint64_t handle) {
    struct mluva_http *http = (struct mluva_http *)(uintptr_t)handle;
    return http->done && http->result == CURLE_OK ? (int64_t)http->length : -1;
}

/* Copy the body mluva_http_length announced. */
void mluva_http_take(uint64_t handle, uint8_t *out, size_t length) {
    struct mluva_http *http = (struct mluva_http *)(uintptr_t)handle;
    size_t count = length < http->length ? length : http->length;
    if (count) memcpy(out, http->body, count);
}
