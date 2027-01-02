/* One large download over the system's libcurl, straight into a private file, for `local.Fetch`.
 *
 * The caller waits in short steps, so that it can stop between two of them by closing the handle.
 * One handle belongs to one thread at a time. */
#define _GNU_SOURCE
#include <curl/curl.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/statvfs.h>
#include <unistd.h>

enum { GOING = 0, COMPLETE = 1, NETWORK = 2, TOO_LARGE = 3, FILES = 4 };

struct mluva_fetch {
    CURLM *multi;
    CURL *curl;
    int file;
    uint64_t received;
    uint64_t limit;
    int32_t state;
};

static size_t on_body(char *piece, size_t size, size_t count, void *owner) {
    struct mluva_fetch *fetch = owner;
    size_t length = size * count;
    long status = 0;
    curl_easy_getinfo(fetch->curl, CURLINFO_RESPONSE_CODE, &status);
    if (status < 200 || status > 299) return CURL_WRITEFUNC_ERROR;
    if (length > fetch->limit - fetch->received) {
        fetch->state = TOO_LARGE;
        return CURL_WRITEFUNC_ERROR;
    }
    for (size_t done = 0; done < length;) {
        ssize_t written = write(fetch->file, piece + done, length - done);
        if (written <= 0) {
            fetch->state = FILES;
            return CURL_WRITEFUNC_ERROR;
        }
        done += (size_t)written;
    }
    fetch->received += length;
    return length;
}

void mluva_fetch_close(uint64_t handle) {
    struct mluva_fetch *fetch = (struct mluva_fetch *)(uintptr_t)handle;
    if (!fetch) return;
    if (fetch->multi && fetch->curl) curl_multi_remove_handle(fetch->multi, fetch->curl);
    if (fetch->curl) curl_easy_cleanup(fetch->curl);
    if (fetch->multi) curl_multi_cleanup(fetch->multi);
    if (fetch->file >= 0) close(fetch->file);
    free(fetch);
}

/* Start fetching `url` into a new file at `path`, never more than `limit` bytes. Redirects are
 * followed, but only to encrypted addresses; a test's stand-in on this computer may be plain.
 * Returns 0 when it could not be set up. */
uint64_t mluva_fetch_open(const uint8_t *url, size_t url_length, const uint8_t *path,
                          size_t path_length, const uint8_t *agent, size_t agent_length,
                          uint64_t limit, int32_t quiet_s) {
    static const char stand_in[] = "http://127.0.0.1:";
    struct mluva_fetch *fetch = calloc(1, sizeof *fetch);
    char *address = strndup((const char *)url, url_length);
    char *target = strndup((const char *)path, path_length);
    char *name = strndup((const char *)agent, agent_length);
    const char *roots = getenv("SSL_CERT_FILE");
    CURLcode set = CURLE_OUT_OF_MEMORY;
    if (fetch) fetch->file = -1;
    if (fetch && address && target && name && (fetch->curl = curl_easy_init()) &&
        (fetch->multi = curl_multi_init())) {
        CURL *curl = fetch->curl;
        const char *allowed = strncmp(address, stand_in, sizeof stand_in - 1) ? "https" : "http,https";
        fetch->limit = limit;
        fetch->file = open(target, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
        curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(curl, CURLOPT_QUICK_EXIT, 1L);
        curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, (long)quiet_s);
        curl_easy_setopt(curl, CURLOPT_LOW_SPEED_LIMIT, 1L);
        curl_easy_setopt(curl, CURLOPT_LOW_SPEED_TIME, (long)quiet_s);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, name);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, on_body);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, fetch);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_MAXREDIRS, 10L);
        set = curl_easy_setopt(curl, CURLOPT_URL, address);
        if (!set) set = curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, allowed);
        if (!set) set = curl_easy_setopt(curl, CURLOPT_REDIR_PROTOCOLS_STR, allowed);
        if (!set) set = curl_easy_setopt(curl, CURLOPT_SSL_VERIFYPEER, 1L);
        if (!set) set = curl_easy_setopt(curl, CURLOPT_SSL_VERIFYHOST, 2L);
        if (!set && roots && *roots) set = curl_easy_setopt(curl, CURLOPT_CAINFO, roots);
        if (!set && fetch->file < 0) fetch->state = FILES;
        if (!set && curl_multi_add_handle(fetch->multi, curl) != CURLM_OK) set = CURLE_FAILED_INIT;
    }
    free(address);
    free(target);
    free(name);
    if (set == CURLE_OK) return (uint64_t)(uintptr_t)fetch;
    mluva_fetch_close((uint64_t)(uintptr_t)fetch);
    return 0;
}

/* Go on for up to `timeout_ms` and tell how the download stands. */
int32_t mluva_fetch_wait(uint64_t handle, int32_t timeout_ms) {
    struct mluva_fetch *fetch = (struct mluva_fetch *)(uintptr_t)handle;
    int running = 0, left = 0;
    if (fetch->state != GOING) return fetch->state;
    CURLMcode code = curl_multi_perform(fetch->multi, &running);
    if (code == CURLM_OK && running) code = curl_multi_poll(fetch->multi, NULL, 0, timeout_ms, NULL);
    for (CURLMsg *message; (message = curl_multi_info_read(fetch->multi, &left));)
        if (message->msg == CURLMSG_DONE && fetch->state == GOING)
            fetch->state = message->data.result == CURLE_OK ? COMPLETE : NETWORK;
    if (code != CURLM_OK && fetch->state == GOING) fetch->state = NETWORK;
    return fetch->state;
}

uint64_t mluva_fetch_received(uint64_t handle) {
    return ((struct mluva_fetch *)(uintptr_t)handle)->received;
}

/* The HTTP status, or 0 when no answer came. */
int32_t mluva_fetch_status(uint64_t handle) {
    long status = 0;
    curl_easy_getinfo(((struct mluva_fetch *)(uintptr_t)handle)->curl, CURLINFO_RESPONSE_CODE, &status);
    return (int32_t)status;
}

/* The bytes this account may still write where `path` is, or -1. */
int64_t mluva_fetch_free_space(const uint8_t *path, size_t length) {
    struct statvfs status;
    char *folder = strndup((const char *)path, length);
    int failed = !folder || statvfs(folder, &status);
    free(folder);
    return failed ? -1 : (int64_t)((uint64_t)status.f_bavail * status.f_frsize);
}
