/* The connection half of `websocket.c` on a Mac, over the system's own URL loading: Apple builds its
 * libcurl without WebSocket. The same five functions with the same answers; `websocket.c` keeps the rest.
 *
 * One handle belongs to one thread at a time. Nothing here logs. */
#import <Foundation/Foundation.h>
#include <stdint.h>

enum { WS_TIMEOUT = -1, WS_CLOSED = -2, WS_FAILED = -3 };
static const NSInteger MAX_MESSAGE_BYTES = 1048576;

/* Fields below the lock are shared with the session's own queue. */
@interface MluvaSocket : NSObject <NSURLSessionWebSocketDelegate>
@property(strong) NSURLSession *session;
@property(strong) NSURLSessionWebSocketTask *task;
@property(strong) NSCondition *lock;
@property(strong) NSMutableArray<NSURLSessionWebSocketMessage *> *arrived;
@property BOOL settled, listening;
@property int32_t end;
@property int32_t status;
/* The message that mluva_ws_receive announced; only the owner's thread uses it. */
@property(strong) NSData *message;
@property BOOL binary;
@end

@implementation MluvaSocket
- (void)endWith:(int32_t)why {
    [self.lock lock];
    if (!self.end) self.end = why;
    self.settled = YES;
    [self.lock broadcast];
    [self.lock unlock];
}
- (void)URLSession:(NSURLSession *)session webSocketTask:(NSURLSessionWebSocketTask *)task didOpenWithProtocol:(NSString *)protocol {
    [self.lock lock];
    self.status = 101;
    self.settled = YES;
    [self.lock broadcast];
    [self.lock unlock];
}
- (void)URLSession:(NSURLSession *)session webSocketTask:(NSURLSessionWebSocketTask *)task didCloseWithCode:(NSURLSessionWebSocketCloseCode)code reason:(NSData *)reason {
    [self endWith:WS_CLOSED];
}
/* A redirect is not followed: the key goes to the named service only. */
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))answer {
    answer(nil);
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    [self.lock lock];
    if (self.status != 101 && [task.response isKindOfClass:NSHTTPURLResponse.class])
        self.status = (int32_t)((NSHTTPURLResponse *)task.response).statusCode;
    /* An answer of 101 that did not open a connection is no answer. */
    if (!self.settled && self.status == 101) self.status = 0;
    [self.lock unlock];
    [self endWith:self.task.closeCode ? WS_CLOSED : WS_FAILED];
}
/* Asks for the next message. The lock is held. */
- (void)listen {
    if (self.listening || self.end) return;
    self.listening = YES;
    [self.task receiveMessageWithCompletionHandler:^(NSURLSessionWebSocketMessage *message, NSError *error) {
        [self.lock lock];
        self.listening = NO;
        if (message) [self.arrived addObject:message];
        else if (!self.end) self.end = self.task.closeCode ? WS_CLOSED : WS_FAILED;
        [self.lock broadcast];
        [self.lock unlock];
    }];
}
@end

static MluvaSocket *socket_of(uint64_t handle) { return (__bridge MluvaSocket *)(void *)(uintptr_t)handle; }

/* Connect with one header for each line of `headers`. Ask mluva_ws_status whether it worked. */
uint64_t mluva_ws_open(const uint8_t *url, size_t url_length, const uint8_t *headers, size_t headers_length, int32_t timeout_ms) {
    @autoreleasepool {
        MluvaSocket *ws = [MluvaSocket new];
        ws.lock = [NSCondition new];
        ws.arrived = [NSMutableArray new];
        NSString *address = [[NSString alloc] initWithBytes:url length:url_length encoding:NSUTF8StringEncoding];
        NSString *lines = headers_length ? [[NSString alloc] initWithBytes:headers length:headers_length encoding:NSUTF8StringEncoding] : @"";
        NSURL *target = address ? [NSURL URLWithString:address] : nil;
        NSString *scheme = target.scheme.lowercaseString;
        if (lines && ([scheme isEqual:@"wss"] || [scheme isEqual:@"ws"])) {
            NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:target];
            request.timeoutInterval = timeout_ms / 1000.0;
            for (NSString *line in [lines componentsSeparatedByString:@"\n"]) {
                NSRange colon = [line rangeOfString:@":"];
                if (colon.location == NSNotFound) continue;
                NSString *value = [line substringFromIndex:NSMaxRange(colon)];
                [request setValue:[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
                    forHTTPHeaderField:[line substringToIndex:colon.location]];
            }
            /* No cookies, caches or stored sign-ins; sound for a server on this computer must not pass a proxy. */
            NSURLSessionConfiguration *plain = NSURLSessionConfiguration.ephemeralSessionConfiguration;
            plain.URLCredentialStorage = nil;
            if ([@[@"127.0.0.1", @"localhost", @"::1", @"[::1]"] containsObject:target.host ?: @""]) plain.connectionProxyDictionary = @{};
            ws.session = [NSURLSession sessionWithConfiguration:plain delegate:ws delegateQueue:nil];
            ws.task = [ws.session webSocketTaskWithRequest:request];
            ws.task.maximumMessageSize = MAX_MESSAGE_BYTES;
            [ws.task resume];
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout_ms / 1000.0];
            [ws.lock lock];
            while (!ws.settled && [ws.lock waitUntilDate:deadline]) {}
            if (!ws.settled) ws.end = WS_FAILED;
            [ws.lock unlock];
        }
        return (uint64_t)(uintptr_t)CFBridgingRetain(ws);
    }
}

void mluva_ws_close(uint64_t handle) {
    if (!handle) return;
    @autoreleasepool {
        MluvaSocket *ws = CFBridgingRelease((void *)(uintptr_t)handle);
        [ws.task cancelWithCloseCode:NSURLSessionWebSocketCloseCodeNormalClosure reason:nil];
        /* The session lets go of its delegate once the farewell is sent. */
        [ws.session finishTasksAndInvalidate];
    }
}

/* 101 for an open connection, else the HTTP status that refused it, or 0 without an answer. */
int32_t mluva_ws_status(uint64_t handle) {
    if (!handle) return 0;
    MluvaSocket *ws = socket_of(handle);
    [ws.lock lock];
    int32_t status = ws.status;
    [ws.lock unlock];
    return status;
}

/* Send one message: 0 when all of it was accepted. */
int32_t mluva_ws_send(uint64_t handle, const uint8_t *message, size_t length, int32_t binary, int32_t timeout_ms) {
    @autoreleasepool {
        MluvaSocket *ws = socket_of(handle);
        NSData *data = [NSData dataWithBytes:message length:length];
        NSURLSessionWebSocketMessage *whole;
        if (binary) whole = [[NSURLSessionWebSocketMessage alloc] initWithData:data];
        else {
            NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            if (!text) return WS_FAILED;
            whole = [[NSURLSessionWebSocketMessage alloc] initWithString:text];
        }
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block BOOL failed = NO;
        [ws.task sendMessage:whole completionHandler:^(NSError *error) {
            failed = error != nil;
            dispatch_semaphore_signal(done);
        }];
        if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, timeout_ms * (int64_t)NSEC_PER_MSEC))) return WS_TIMEOUT;
        return failed ? WS_FAILED : 0;
    }
}

/* Wait for one complete message. Returns its length, or a negative WS_ value. */
int64_t mluva_ws_receive(uint64_t handle, int32_t timeout_ms) {
    @autoreleasepool {
        MluvaSocket *ws = socket_of(handle);
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout_ms / 1000.0];
        [ws.lock lock];
        [ws listen];
        while (!ws.arrived.count && !ws.end && [ws.lock waitUntilDate:deadline]) {}
        NSURLSessionWebSocketMessage *next = ws.arrived.firstObject;
        if (next) [ws.arrived removeObjectAtIndex:0];
        int32_t end = ws.end;
        [ws.lock unlock];
        if (!next) return end ? end : WS_TIMEOUT;
        ws.binary = next.type == NSURLSessionWebSocketMessageTypeData;
        ws.message = ws.binary ? next.data : [next.string dataUsingEncoding:NSUTF8StringEncoding];
        return (int64_t)ws.message.length;
    }
}

/* Whether the message the last mluva_ws_receive announced is binary. */
int32_t mluva_ws_binary(uint64_t handle) { return socket_of(handle).binary; }

/* Copy the message the last mluva_ws_receive announced. */
void mluva_ws_take(uint64_t handle, uint8_t *out, size_t length) {
    NSData *message = socket_of(handle).message;
    if (message) [message getBytes:out length:length];
}
