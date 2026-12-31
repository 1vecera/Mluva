/* A WebSocket client over the system's libcurl, for `speech.Socket`.
 *
 * One handle belongs to one thread at a time. Nothing here logs, and the key is wiped from this
 * file's own buffers as soon as the connection has been attempted.
 * Apple's libcurl has no WebSocket, so a Mac takes the connection itself from `websocket_mac.m`. */
#define _GNU_SOURCE
#include <curl/curl.h>
#include <errno.h>
#include <poll.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#ifdef __APPLE__
#include <sys/random.h>
#endif

#ifndef __APPLE__
#define MAX_MESSAGE_BYTES 1048576

enum { WS_TIMEOUT = -1, WS_CLOSED = -2, WS_FAILED = -3 };

struct mluva_ws {
    CURL *curl;
    int status;
    char *message;
    size_t length;
    size_t capacity;
    int complete;
    int binary;
};

int mluva_http_lines(struct curl_slist **list, const uint8_t *lines, size_t length);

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

void mluva_ws_close(uint64_t handle) {
    struct mluva_ws *ws = (struct mluva_ws *)(uintptr_t)handle;
    if (!ws) return;
    if (ws->curl) {
        size_t sent = 0;
        if (ws->status == 101) (void)curl_ws_send(ws->curl, "", 0, &sent, 0, CURLWS_CLOSE);
        curl_easy_cleanup(ws->curl);
    }
    free(ws->message);
    free(ws);
}

/* Connect with one header for each line of `headers`. Ask mluva_ws_status whether it worked. */
uint64_t mluva_ws_open(const uint8_t *url, size_t url_length, const uint8_t *headers,
                       size_t headers_length, int32_t timeout_ms) {
    pthread_once(&curl_once, start_curl);
    struct mluva_ws *ws = calloc(1, sizeof *ws);
    char *address = strndup((const char *)url, url_length);
    struct curl_slist *list = NULL;
    if (ws && address && mluva_http_lines(&list, headers, headers_length) &&
        (ws->curl = curl_easy_init())) {
        CURL *curl = ws->curl;
        curl_easy_setopt(curl, CURLOPT_URL, address);
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, list);
        curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT_MS, (long)timeout_ms);
        CURLcode result = curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, "ws,wss");
        /* Sound for a server on this computer must not pass a system proxy. */
        if (!result) result = curl_easy_setopt(curl, CURLOPT_NOPROXY, "127.0.0.1,localhost,::1");
        if (!result) result = curl_easy_setopt(curl, CURLOPT_CONNECT_ONLY, 2L);
        if (!result) result = curl_easy_perform(curl);
        long status = 0;
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &status);
        ws->status = result == CURLE_OK || status != 101 ? (int)status : 0;
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, NULL);
    }
    for (struct curl_slist *line = list; line; line = line->next)
        explicit_bzero(line->data, strlen(line->data));
    curl_slist_free_all(list);
    free(address);
    return (uint64_t)(uintptr_t)ws;
}

/* 101 for an open connection, else the HTTP status that refused it, or 0 without an answer. */
int32_t mluva_ws_status(uint64_t handle) {
    struct mluva_ws *ws = (struct mluva_ws *)(uintptr_t)handle;
    return ws ? ws->status : 0;
}

/* Send one message: 0 when all of it was accepted. */
int32_t mluva_ws_send(uint64_t handle, const uint8_t *message, size_t length,
                      int32_t binary, int32_t timeout_ms) {
    struct mluva_ws *ws = (struct mluva_ws *)(uintptr_t)handle;
    int64_t deadline = now_ms() + timeout_ms;
    size_t offset = 0;
    for (;;) {
        size_t sent = 0;
        CURLcode result =
            curl_ws_send(ws->curl, message + offset, length - offset, &sent, 0,
                         binary ? CURLWS_BINARY : CURLWS_TEXT);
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
        /* libcurl itself answers a ping. */
        if (!(frame->flags & (CURLWS_TEXT | CURLWS_BINARY))) continue;
        ws->binary = (frame->flags & CURLWS_BINARY) != 0;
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

/* Whether the message the last mluva_ws_receive announced is binary. */
int32_t mluva_ws_binary(uint64_t handle) { return ((struct mluva_ws *)(uintptr_t)handle)->binary; }

/* Copy the message the last mluva_ws_receive announced. */
void mluva_ws_take(uint64_t handle, uint8_t *out, size_t length) {
    struct mluva_ws *ws = (struct mluva_ws *)(uintptr_t)handle;
    size_t count = length < ws->length ? length : ws->length;
    if (count) memcpy(out, ws->message, count);
}
#endif

/* Random bytes that name a connection; not a secret. */
void mluva_ws_random(uint8_t *out, size_t length) {
    if (getentropy(out, length) != 0) memset(out, 0, length);
}

/* The time of day in milliseconds since 1970. */
int64_t mluva_ws_wall_ms(void) {
    struct timespec now;
    clock_gettime(CLOCK_REALTIME, &now);
    return (int64_t)now.tv_sec * 1000 + now.tv_nsec / 1000000;
}
