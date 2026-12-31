/* A WebSocket client over the system's libcurl, for `speech.Socket`.
 *
 * One handle belongs to one thread at a time. Nothing here logs, and the key is wiped from this
 * file's own buffers as soon as the connection has been attempted. */
#define _GNU_SOURCE
#include <curl/curl.h>
#include <errno.h>
#include <poll.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define MAX_MESSAGE_BYTES 1048576

enum { WS_TIMEOUT = -1, WS_CLOSED = -2, WS_FAILED = -3 };

struct mluva_ws {
    CURL *curl;
    char *message;
    size_t length;
    size_t capacity;
    int complete;
};

static pthread_once_t curl_once = PTHREAD_ONCE_INIT;
static void start_curl(void) { curl_global_init(CURL_GLOBAL_DEFAULT); }

static int64_t now_ms(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return (int64_t)now.tv_sec * 1000 + now.tv_nsec / 1000000;
}

/* Wait until the socket is ready or the deadline passes: 1 ready, 0 deadline, -1 failure. */
static int wait_socket(CURL *curl, short events, int64_t deadline) {
    curl_socket_t descriptor = CURL_SOCKET_BAD;
    if (curl_easy_getinfo(curl, CURLINFO_ACTIVESOCKET, &descriptor) != CURLE_OK ||
        descriptor == CURL_SOCKET_BAD)
        return -1;
    for (;;) {
        int64_t left = deadline - now_ms();
        struct pollfd waited = {.fd = descriptor, .events = events};
        int ready = poll(&waited, 1, left > 0 ? (int)left : 0);
        if (ready >= 0) return ready > 0;
        if (errno != EINTR) return -1;
    }
}

static char *joined(const char *prefix, const uint8_t *text, size_t length) {
    size_t before = strlen(prefix);
    char *result = malloc(before + length + 1);
    if (!result) return NULL;
    memcpy(result, prefix, before);
    if (length) memcpy(result + before, text, length);
    result[before + length] = 0;
    return result;
}

void mluva_ws_close(uint64_t handle) {
    struct mluva_ws *ws = (struct mluva_ws *)(uintptr_t)handle;
    if (!ws) return;
    if (ws->curl) {
        size_t sent = 0;
        (void)curl_ws_send(ws->curl, "", 0, &sent, 0, CURLWS_CLOSE);
        curl_easy_cleanup(ws->curl);
    }
    free(ws->message);
    free(ws);
}

/* Connect with the key in the `xi-api-key` header. Returns 0 when the service was not reached. */
uint64_t mluva_ws_open(const uint8_t *url, size_t url_length, const uint8_t *key,
                       size_t key_length, int32_t timeout_ms) {
    pthread_once(&curl_once, start_curl);
    struct mluva_ws *ws = calloc(1, sizeof *ws);
    char *address = joined("", url, url_length);
    char *secret = joined("xi-api-key: ", key, key_length);
    struct curl_slist *headers = secret ? curl_slist_append(NULL, secret) : NULL;
    CURLcode result = CURLE_OUT_OF_MEMORY;
    if (ws && address && headers && (ws->curl = curl_easy_init())) {
        CURL *curl = ws->curl;
        curl_easy_setopt(curl, CURLOPT_URL, address);
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "mluva-blood");
        curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT_MS, (long)timeout_ms);
        result = curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, "ws,wss");
        if (result == CURLE_OK) result = curl_easy_setopt(curl, CURLOPT_CONNECT_ONLY, 2L);
        if (result == CURLE_OK) result = curl_easy_perform(curl);
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, NULL);
    }
    if (headers) explicit_bzero(headers->data, strlen(headers->data));
    curl_slist_free_all(headers);
    if (secret) explicit_bzero(secret, strlen(secret));
    free(secret);
    free(address);
    if (result == CURLE_OK) return (uint64_t)(uintptr_t)ws;
    if (ws && ws->curl) curl_easy_cleanup(ws->curl);
    free(ws);
    return 0;
}

/* Send one text message: 0 when all of it was accepted. */
int32_t mluva_ws_send(uint64_t handle, const uint8_t *text, size_t length, int32_t timeout_ms) {
    struct mluva_ws *ws = (struct mluva_ws *)(uintptr_t)handle;
    int64_t deadline = now_ms() + timeout_ms;
    size_t offset = 0;
    for (;;) {
        size_t sent = 0;
        CURLcode result =
            curl_ws_send(ws->curl, text + offset, length - offset, &sent, 0, CURLWS_TEXT);
        offset += sent;
        if (result == CURLE_OK && offset >= length) return 0;
        if (result != CURLE_OK && result != CURLE_AGAIN) return WS_FAILED;
        if (result == CURLE_AGAIN) {
            int ready = wait_socket(ws->curl, POLLOUT, deadline);
            if (ready <= 0) return ready == 0 ? WS_TIMEOUT : WS_FAILED;
        }
    }
}

/* Wait for one complete message. Returns its length, or a negative WS_ value. */
int64_t mluva_ws_receive(uint64_t handle, int32_t timeout_ms) {
    struct mluva_ws *ws = (struct mluva_ws *)(uintptr_t)handle;
    int64_t deadline = now_ms() + timeout_ms;
    if (ws->complete) ws->length = 0;
    ws->complete = 0;
    for (;;) {
        char piece[16384];
        size_t received = 0;
        const struct curl_ws_frame *frame = NULL;
        CURLcode result = curl_ws_recv(ws->curl, piece, sizeof piece, &received, &frame);
        if (result == CURLE_AGAIN) {
            int ready = wait_socket(ws->curl, POLLIN, deadline);
            if (ready <= 0) return ready == 0 ? WS_TIMEOUT : WS_FAILED;
            continue;
        }
        if (result == CURLE_GOT_NOTHING) return WS_CLOSED;
        if (result != CURLE_OK || !frame) return WS_FAILED;
        if (frame->flags & CURLWS_CLOSE) return WS_CLOSED;
        if (!(frame->flags & (CURLWS_TEXT | CURLWS_BINARY))) continue;
        if (received > MAX_MESSAGE_BYTES - ws->length) return WS_FAILED;
        if (ws->length + received > ws->capacity) {
            size_t capacity = (ws->length + received) * 2;
            char *grown = realloc(ws->message, capacity);
            if (!grown) return WS_FAILED;
            ws->message = grown;
            ws->capacity = capacity;
        }
        if (received) memcpy(ws->message + ws->length, piece, received);
        ws->length += received;
        if (frame->bytesleft == 0 && !(frame->flags & CURLWS_CONT)) {
            ws->complete = 1;
            return (int64_t)ws->length;
        }
    }
}

/* Copy the message the last mluva_ws_receive announced. */
void mluva_ws_take(uint64_t handle, uint8_t *out, size_t length) {
    struct mluva_ws *ws = (struct mluva_ws *)(uintptr_t)handle;
    size_t count = length < ws->length ? length : ws->length;
    if (count) memcpy(out, ws->message, count);
}
