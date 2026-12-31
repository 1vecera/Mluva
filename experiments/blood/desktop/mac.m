/* What only a Mac's own frameworks can do, as words that the program answers when it starts itself again:
 * `mluva-blood record|devices|front|paste|keys`. The app then works with programs, as it does on Linux, and
 * a permission that is missing ends one short-lived process and not the app.
 * The calls and the rules are those of the Swift app in `macos/Sources/MluvaKit`. */
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
#import <Carbon/Carbon.h>
#import <CoreAudio/CoreAudio.h>
#include <errno.h>
#include <stdio.h>
#include <unistd.h>

/* `platform.blood` reads these. */
enum { DONE = 0, FAILED = 1, UNKNOWN = -1, NOT_ALLOWED = 3, CHANGED = 4 };

/* The microphone. */

static void heard(void *none, AudioQueueRef queue, AudioQueueBufferRef buffer, const AudioTimeStamp *start,
                  UInt32 packets, const AudioStreamPacketDescription *descriptions) {
    (void)none, (void)start, (void)packets, (void)descriptions;
    const char *at = buffer->mAudioData;
    for (size_t left = buffer->mAudioDataByteSize; left > 0;) {
        ssize_t written = write(STDOUT_FILENO, at, left);
        if (written < 0 && errno == EINTR) continue;
        /* The app has stopped listening or has ended. */
        if (written <= 0) _exit(DONE);
        at += written, left -= (size_t)written;
    }
    AudioQueueEnqueueBuffer(queue, buffer, 0, NULL);
}

/* Writes raw 16 kHz, 16-bit mono sound until nobody reads it. `device` is a CoreAudio identifier, empty for the usual one. */
static int record(NSString *device) {
    AVAuthorizationStatus allowed = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (allowed == AVAuthorizationStatusNotDetermined) {
        dispatch_semaphore_t answered = dispatch_semaphore_create(0);
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL yes) { (void)yes; dispatch_semaphore_signal(answered); }];
        dispatch_semaphore_wait(answered, DISPATCH_TIME_FOREVER);
        allowed = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    }
    if (allowed != AVAuthorizationStatusAuthorized) return NOT_ALLOWED;
    AudioStreamBasicDescription sound = {
        .mSampleRate = 16000, .mFormatID = kAudioFormatLinearPCM,
        .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
        .mBytesPerPacket = 2, .mFramesPerPacket = 1, .mBytesPerFrame = 2, .mChannelsPerFrame = 1, .mBitsPerChannel = 16,
    };
    AudioQueueRef queue = NULL;
    /* Without a run loop of ours the queue calls back on a thread of its own. */
    if (AudioQueueNewInput(&sound, heard, NULL, NULL, NULL, 0, &queue)) return FAILED;
    if (device.length) {
        CFStringRef identifier = (__bridge CFStringRef)device;
        if (AudioQueueSetProperty(queue, kAudioQueueProperty_CurrentDevice, &identifier, sizeof identifier)) return FAILED;
    }
    for (int i = 0; i < 8; i++) {
        AudioQueueBufferRef buffer = NULL;
        /* 20 ms each. */
        if (AudioQueueAllocateBuffer(queue, 640, &buffer) || AudioQueueEnqueueBuffer(queue, buffer, 0, NULL)) return FAILED;
    }
    if (AudioQueueStart(queue, NULL)) return FAILED;
    for (;;) pause();
}

/* The microphones and outputs. No device is opened. */

static NSString *text_of(AudioObjectID object, AudioObjectPropertySelector what) {
    AudioObjectPropertyAddress address = {what, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    CFStringRef text = NULL;
    UInt32 size = sizeof text;
    return AudioObjectGetPropertyData(object, &address, 0, NULL, &size, &text) || !text ? @"" : CFBridgingRelease(text);
}

static BOOL has_streams(AudioObjectID device, AudioObjectPropertyScope side) {
    AudioObjectPropertyAddress address = {kAudioDevicePropertyStreams, side, kAudioObjectPropertyElementMain};
    UInt32 size = 0;
    return !AudioObjectGetPropertyDataSize(device, &address, 0, NULL, &size) && size > 0;
}

/* One line for each side of a device: `input` or `output`, its identifier and its name, with tabs between. */
static int devices(void) {
    AudioObjectPropertyAddress address = {kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &address, 0, NULL, &size)) return FAILED;
    NSMutableData *list = [NSMutableData dataWithLength:size];
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, 0, NULL, &size, list.mutableBytes)) return FAILED;
    const AudioObjectID *found = list.bytes;
    for (UInt32 i = 0; i < size / sizeof *found; i++) {
        const char *identifier = text_of(found[i], kAudioDevicePropertyDeviceUID).UTF8String;
        const char *name = text_of(found[i], kAudioObjectPropertyName).UTF8String;
        if (has_streams(found[i], kAudioObjectPropertyScopeInput)) printf("input\t%s\t%s\n", identifier, name);
        if (has_streams(found[i], kAudioObjectPropertyScopeOutput)) printf("output\t%s\t%s\n", identifier, name);
    }
    return DONE;
}

/* The program in front, and one paste into it. */

/* Its process number and its program's path, or nothing when it is the app that asks. */
static int front(void) {
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (app && app.processIdentifier != getppid()) printf("%d\t%s\n", app.processIdentifier, app.executableURL.path.UTF8String ?: "");
    return DONE;
}

/* Presses Command+V once, only while `program` is still in front and nobody types a password. */
static int paste(NSString *program) {
    if (!AXIsProcessTrusted()) return NOT_ALLOWED;
    if (![NSWorkspace.sharedWorkspace.frontmostApplication.executableURL.path isEqual:program] || IsSecureEventInputEnabled()) return CHANGED;
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStateCombinedSessionState);
    CGEventRef down = CGEventCreateKeyboardEvent(source, kVK_ANSI_V, true), up = CGEventCreateKeyboardEvent(source, kVK_ANSI_V, false);
    if (!down || !up) return FAILED;
    CGEventSetFlags(down, kCGEventFlagMaskCommand);
    CGEventSetFlags(up, kCGEventFlagMaskCommand);
    CGEventPost(kCGHIDEventTap, down);
    CGEventPost(kCGHIDEventTap, up);
    /* The events go out before this process ends. */
    usleep(50000);
    return DONE;
}

/* Keys that work in every window, through Carbon. They need no permission and see no other typing. */

static NSMutableArray<NSString *> *names;
enum { KEYS = 'MLVB' };

static void say(const char *what, NSUInteger key) {
    printf("%s\t%s\n", what, names[key].UTF8String);
    fflush(stdout);
}

static OSStatus on_key(EventHandlerCallRef next, EventRef event, void *none) {
    (void)next, (void)none;
    EventHotKeyID key;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof key, NULL, &key) ||
        key.signature != KEYS || key.id >= names.count) return eventNotHandledErr;
    say(GetEventKind(event) == kEventHotKeyPressed ? "pressed" : "released", key.id);
    return noErr;
}

/* Each of `wanted` is `name=code:modifiers`. Tells what becomes of the keys until its input ends. */
static int keys(NSArray<NSString *> *wanted) {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    names = [NSMutableArray new];
    EventTypeSpec kinds[] = {{kEventClassKeyboard, kEventHotKeyPressed}, {kEventClassKeyboard, kEventHotKeyReleased}};
    if (InstallEventHandler(GetApplicationEventTarget(), on_key, 2, kinds, NULL, NULL)) return FAILED;
    for (NSString *one in wanted) {
        NSArray<NSString *> *halves = [one componentsSeparatedByString:@"="];
        NSArray<NSString *> *key = [halves.lastObject componentsSeparatedByString:@":"];
        if (halves.count != 2 || key.count != 2) return FAILED;
        EventHotKeyID identifier = {KEYS, (UInt32)names.count};
        [names addObject:halves[0]];
        EventHotKeyRef held = NULL;
        OSStatus status = RegisterEventHotKey((UInt32)key[0].intValue, (UInt32)key[1].intValue, identifier, GetApplicationEventTarget(), 0, &held);
        say(status || !held ? "refused" : "bound", identifier.id);
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        char drop[64];
        for (;;) {
            ssize_t got = read(STDIN_FILENO, drop, sizeof drop);
            if (got == 0 || (got < 0 && errno != EINTR)) _exit(DONE);
        }
    });
    [NSApp run];
    return DONE;
}

/* Answers a word, given with its arguments one on each line; -1 when it is none of these. */
int32_t mluva_desktop_word(const uint8_t *line, size_t length) {
    @autoreleasepool {
        NSArray<NSString *> *words = [[[NSString alloc] initWithBytes:line length:length encoding:NSUTF8StringEncoding] componentsSeparatedByString:@"\n"];
        NSString *word = words.firstObject;
        int code = UNKNOWN;
        if ([word isEqual:@"record"]) code = record(words.count > 1 ? words[1] : @"");
        else if ([word isEqual:@"devices"]) code = devices();
        else if ([word isEqual:@"front"]) code = front();
        else if ([word isEqual:@"paste"] && words.count == 2) code = paste(words[1]);
        else if ([word isEqual:@"keys"] && words.count > 1) code = keys([words subarrayWithRange:NSMakeRange(1, words.count - 1)]);
        fflush(stdout);
        return code;
    }
}

/* The part of the active screen that the menu bar and the Dock leave free: left, bottom, width, height. */
int32_t mluva_desktop_screen(float *out, size_t length) {
    NSScreen *screen = NSScreen.mainScreen;
    if (!screen || length != 4) return 0;
    NSRect free = screen.visibleFrame;
    out[0] = (float)free.origin.x, out[1] = (float)free.origin.y, out[2] = (float)free.size.width, out[3] = (float)free.size.height;
    return 1;
}
