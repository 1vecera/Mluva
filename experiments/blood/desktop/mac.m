/* What only a Mac's own frameworks can do. Sound and keys are words that the program answers when it starts itself
 * again, `mluva-blood record|play|devices|keys`, so the app works with programs there as it does on Linux. The rest are
 * calls that tell facts or do one thing; what to make of them is decided in Blood.
 * The calls are those of the Swift app in `macos/Sources/MluvaKit`. */
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
#import <Carbon/Carbon.h>
#import <CoreAudio/CoreAudio.h>
#import <ImageIO/ImageIO.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <ServiceManagement/ServiceManagement.h>
#include <errno.h>
#include <stdatomic.h>
#include <stdio.h>
#include <unistd.h>

enum { DONE = 0, FAILED = 1, UNKNOWN = -1, NOT_ALLOWED = 3 };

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

static AudioStreamBasicDescription mono(double rate) {
    return (AudioStreamBasicDescription){
        .mSampleRate = rate, .mFormatID = kAudioFormatLinearPCM,
        .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
        .mBytesPerPacket = 2, .mFramesPerPacket = 1, .mBytesPerFrame = 2, .mChannelsPerFrame = 1, .mBitsPerChannel = 16,
    };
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
    AudioStreamBasicDescription sound = mono(16000);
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

static void said(void *free_buffers, AudioQueueRef queue, AudioQueueBufferRef buffer) {
    (void)queue, (void)buffer;
    dispatch_semaphore_signal((__bridge dispatch_semaphore_t)free_buffers);
}

/* Plays the raw 24 kHz, 16-bit mono sound of its input through the usual output. */
static int play(void) {
    enum { BUFFERS = 3, BYTES = 9600 };
    /* It may not end below the count it was made with. */
    dispatch_semaphore_t free_buffers = dispatch_semaphore_create(0);
    for (int i = 0; i < BUFFERS; i++) dispatch_semaphore_signal(free_buffers);
    AudioStreamBasicDescription sound = mono(24000);
    AudioQueueRef queue = NULL;
    AudioQueueBufferRef buffers[BUFFERS];
    if (AudioQueueNewOutput(&sound, said, (__bridge void *)free_buffers, NULL, NULL, 0, &queue)) return FAILED;
    for (int i = 0; i < BUFFERS; i++) if (AudioQueueAllocateBuffer(queue, BYTES, &buffers[i])) return FAILED;
    /* The buffers come back in the order they went out. */
    for (size_t i = 0;; i++) {
        AudioQueueBufferRef next = buffers[i % BUFFERS];
        dispatch_semaphore_wait(free_buffers, DISPATCH_TIME_FOREVER);
        next->mAudioDataByteSize = (UInt32)fread(next->mAudioData, 2, BYTES / 2, stdin) * 2;
        if (!next->mAudioDataByteSize) break;
        if (AudioQueueEnqueueBuffer(queue, next, 0, NULL) || (i == 0 && AudioQueueStart(queue, NULL))) return FAILED;
    }
    for (int i = 1; i < BUFFERS; i++) dispatch_semaphore_wait(free_buffers, DISPATCH_TIME_FOREVER);
    /* A buffer comes back when it was read, a moment before it was heard. */
    usleep(200000);
    return DONE;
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
        else if ([word isEqual:@"play"]) code = play();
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

static int64_t give(NSString *text, uint8_t *out, size_t room) {
    NSUInteger used = 0;
    [text getBytes:out maxLength:room usedLength:&used encoding:NSUTF8StringEncoding options:0 range:NSMakeRange(0, text.length) remainingRange:NULL];
    return (int64_t)used;
}

/* The field that has the keyboard, and one paste into it. Any thread may ask. */

enum { PLACES = 16 };
/* The latest fields and their windows, by the number that `look` gave them. */
static id fields[PLACES], windows[PLACES];
static int64_t looks;

static id ask(id element, CFStringRef what) {
    CFTypeRef found = NULL;
    return element && !AXUIElementCopyAttributeValue((__bridge AXUIElementRef)element, what, &found) ? CFBridgingRelease(found) : nil;
}

/* Where the caret of a remembered field is, in UTF-16 units, or -1. The field's text is never read. */
int64_t mluva_desktop_caret(int64_t place) {
    @autoreleasepool {
        id field;
        @synchronized(NSApplication.class) { field = fields[place % PLACES]; }
        id value = ask(field, kAXSelectedTextRangeAttribute);
        CFRange range;
        return value && CFGetTypeID((__bridge CFTypeRef)value) == AXValueGetTypeID() &&
            AXValueGetValue((__bridge AXValueRef)value, kAXValueTypeCFRange, &range) ? range.location : -1;
    }
}

/* Remembers what has the keyboard now. The facts: its number, the process, whether Accessibility is allowed, whether a
 * password is being typed, and whether there is a field. The text: the program's path and its name. */
int64_t mluva_desktop_look(int64_t *facts, size_t count, uint8_t *out, size_t room) {
    @autoreleasepool {
        NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
        if (!app || app.processIdentifier == getpid() || count != 5) return 0;
        BOOL allowed = AXIsProcessTrusted();
        id program = allowed ? CFBridgingRelease(AXUIElementCreateApplication(app.processIdentifier)) : nil;
        if (program) AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)program, 1);
        id window = ask(program, kAXFocusedWindowAttribute), field = ask(program, kAXFocusedUIElementAttribute);
        BOOL secret = IsSecureEventInputEnabled() || [ask(field, kAXSubroleAttribute) isEqual:(__bridge id)kAXSecureTextFieldSubrole];
        @synchronized(NSApplication.class) {
            facts[0] = looks++;
            fields[facts[0] % PLACES] = field, windows[facts[0] % PLACES] = window;
        }
        facts[1] = app.processIdentifier, facts[2] = allowed, facts[3] = secret, facts[4] = field != nil;
        return give([NSString stringWithFormat:@"%@\t%@", app.executableURL.path ?: @"", app.localizedName ?: @"the app"], out, room);
    }
}

/* Whether two remembered places have the same field (1) and the same window, or one without a known window (2). */
int32_t mluva_desktop_same(int64_t a, int64_t b) {
    @synchronized(NSApplication.class) {
        id field = fields[a % PLACES], window = windows[a % PLACES], other = windows[b % PLACES];
        return (field && [field isEqual:fields[b % PLACES]] ? 1 : 0) | (!window || !other || [window isEqual:other] ? 2 : 0);
    }
}

/* Presses Command+V once. */
int32_t mluva_desktop_press(void) {
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStateCombinedSessionState);
    CGEventRef down = CGEventCreateKeyboardEvent(source, kVK_ANSI_V, true), up = CGEventCreateKeyboardEvent(source, kVK_ANSI_V, false);
    if (down && up) {
        CGEventSetFlags(down, kCGEventFlagMaskCommand);
        CGEventSetFlags(up, kCGEventFlagMaskCommand);
        CGEventPost(kCGHIDEventTap, down);
        CGEventPost(kCGHIDEventTap, up);
    }
    if (source) CFRelease(source);
    if (down) CFRelease(down);
    if (up) CFRelease(up);
    return down && up;
}

/* The pointer, the screens and their pictures. */

/* The held modifiers as `CGEventFlags`, the pointer counted from the top left, and how often the Space changed. The text:
 * the name of the program in front, unless it is this one. */
int64_t mluva_desktop_hand(double *now, size_t count, uint8_t *out, size_t room) {
    static _Atomic int spaces;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceActiveSpaceDidChangeNotification object:nil queue:nil
                                                                usingBlock:^(NSNotification *note) { (void)note; spaces++; }];
    });
    @autoreleasepool {
        CGEventRef event = CGEventCreate(NULL);
        if (!event || count != 4) return 0;
        CGPoint at = CGEventGetLocation(event);
        CFRelease(event);
        now[0] = (double)CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState), now[1] = at.x, now[2] = at.y, now[3] = spaces;
        NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
        return app.processIdentifier == getpid() ? 0 : give(app.localizedName ?: app.bundleIdentifier ?: @"", out, room);
    }
}

/* One line for each screen: its name, AppKit's left, bottom, width and height, its scale and its number. For the main thread. */
int64_t mluva_desktop_screens(uint8_t *out, size_t room) {
    @autoreleasepool {
        NSMutableString *lines = [NSMutableString new];
        for (NSScreen *screen in NSScreen.screens) {
            NSRect f = screen.frame;
            [lines appendFormat:@"%@\t%f\t%f\t%f\t%f\t%f\t%@\n", screen.localizedName, f.origin.x, f.origin.y, f.size.width, f.size.height,
                                screen.backingScaleFactor, screen.deviceDescription[@"NSScreenNumber"]];
        }
        return give(lines, out, room);
    }
}

/* This process, the one in front, then one line for each window on show from front to back: its process, its layer and its
 * box counted from the top left. Titles are not read. */
int64_t mluva_desktop_windows(uint8_t *out, size_t room) {
    @autoreleasepool {
        NSMutableString *lines = [NSMutableString stringWithFormat:@"%d\t%d\n", getpid(), NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier];
        NSArray<NSDictionary *> *all = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
        for (NSDictionary *one in all) {
            CGRect box;
            if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)one[(id)kCGWindowBounds], &box)) continue;
            [lines appendFormat:@"%@\t%@\t%f\t%f\t%f\t%f\n", one[(id)kCGWindowOwnerPID], one[(id)kCGWindowLayer], box.origin.x, box.origin.y, box.size.width, box.size.height];
        }
        return give(lines, out, room);
    }
}

/* A JPEG picture of a screen without this program's windows, kept in memory only. Returns its size, or 0. */
int64_t mluva_desktop_picture(uint32_t display, uint32_t width, uint32_t height, uint8_t *out, size_t room) {
    if (!CGPreflightScreenCaptureAccess()) return 0;
    @autoreleasepool {
        NSMutableData *jpeg = [NSMutableData new];
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        [SCShareableContent getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *there, NSError *error) {
            SCDisplay *found = nil;
            for (SCDisplay *one in there.displays) if (one.displayID == display) found = one;
            if (error || !found) { dispatch_semaphore_signal(done); return; }
            NSMutableArray<SCWindow *> *own = [NSMutableArray new];
            for (SCWindow *one in there.windows) if (one.owningApplication.processID == getpid()) [own addObject:one];
            SCStreamConfiguration *how = [SCStreamConfiguration new];
            how.width = width, how.height = height, how.showsCursor = NO, how.captureResolution = SCCaptureResolutionBest;
            [SCScreenshotManager captureImageWithFilter:[[SCContentFilter alloc] initWithDisplay:found excludingWindows:own] configuration:how
                                      completionHandler:^(CGImageRef image, NSError *failed) {
                CGImageDestinationRef to = image && !failed ? CGImageDestinationCreateWithData((__bridge CFMutableDataRef)jpeg, CFSTR("public.jpeg"), 1, NULL) : NULL;
                if (to) {
                    CGImageDestinationAddImage(to, image, (__bridge CFDictionaryRef)@{(id)kCGImageDestinationLossyCompressionQuality: @0.9});
                    if (!CGImageDestinationFinalize(to)) jpeg.length = 0;
                    CFRelease(to);
                }
                dispatch_semaphore_signal(done);
            }];
        }];
        /* A picture that comes later than this is nobody's any more. */
        if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)) || jpeg.length > room) return 0;
        memcpy(out, jpeg.bytes, jpeg.length);
        return (int64_t)jpeg.length;
    }
}

/* What the person allows. `what`: 0 the microphone, 1 Accessibility, 2 Screen Recording, 3 opening at login. `wish`: 0 only
 * looks, 1 asks for it or opens its page in System Settings, 2 gives it up, which only the last one can.
 * Returns 0 for not yet, 1 for allowed, 2 when only System Settings can change it, -1 when the wish failed. */
int32_t mluva_desktop_allowed(int32_t what, int32_t wish) {
    @autoreleasepool {
        if (what == 3) {
            SMAppService *login = SMAppService.mainAppService;
            BOOL done = wish == 1 ? [login registerAndReturnError:nil] : wish == 2 ? [login unregisterAndReturnError:nil] : YES;
            if (!done && login.status != SMAppServiceStatusRequiresApproval) return -1;
            return login.status == SMAppServiceStatusEnabled ? 1 : login.status == SMAppServiceStatusRequiresApproval ? 2 : 0;
        }
        AVAuthorizationStatus sound = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
        if (wish == 1) {
            if (what == 0 && sound == AVAuthorizationStatusNotDetermined) {
                [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL yes) { (void)yes; }];
                return 0;
            }
            if (what == 1) AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge id)kAXTrustedCheckOptionPrompt: @YES});
            if (what == 2) CGRequestScreenCaptureAccess();
            NSString *page = @[@"Privacy_Microphone", @"Privacy_Accessibility", @"Privacy_ScreenCapture"][(NSUInteger)what];
            [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:[@"x-apple.systempreferences:com.apple.preference.security?" stringByAppendingString:page]]];
        }
        if (what == 0) return sound == AVAuthorizationStatusAuthorized ? 1 : sound == AVAuthorizationStatusNotDetermined ? 0 : 2;
        return what == 1 ? AXIsProcessTrusted() : CGPreflightScreenCaptureAccess();
    }
}

/* Brings this program's windows before those of the others. */
int32_t mluva_desktop_forward(void) {
    [NSApp activateIgnoringOtherApps:YES];
    return 1;
}

/* The menu-bar item. Everything here belongs to the main thread. */

static NSString *picked;
static int bell;

@interface MluvaMenu : NSObject
@end
@implementation MluvaMenu
- (void)pick:(NSMenuItem *)item {
    picked = item.representedObject;
    (void)!write(bell, "", 1);
}
@end

/* Shows the item with these lines: the depth, the word it is picked by, its function key or 0, and its title. A line without a
 * word cannot be picked, and one without a title divides. Picking writes a byte to `ring`. */
int32_t mluva_desktop_menu(const uint8_t *text, size_t length, int32_t recording, int32_t ring) {
    static NSStatusItem *item;
    static MluvaMenu *target;
    @autoreleasepool {
        if (!item) {
            target = [MluvaMenu new];
            item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
            NSImage *mark = [NSBundle.mainBundle imageForResource:@"MenuBarMark"] ?: [NSImage imageWithSystemSymbolName:@"waveform" accessibilityDescription:nil];
            mark.size = NSMakeSize(18, 18);
            mark.template = YES;
            item.button.image = mark;
        }
        bell = ring;
        item.button.alphaValue = recording ? 1 : 0.85;
        item.button.accessibilityLabel = recording ? @"Mluva, recording" : @"Mluva";
        NSMenu *menu = [NSMenu new], *inner = nil;
        menu.autoenablesItems = NO;
        for (NSString *line in [[[NSString alloc] initWithBytes:text length:length encoding:NSUTF8StringEncoding] componentsSeparatedByString:@"\n"]) {
            NSArray<NSString *> *parts = [line componentsSeparatedByString:@"\t"];
            if (parts.count != 4) continue;
            int key = parts[2].intValue;
            NSMenuItem *one = parts[3].length ? [[NSMenuItem alloc] initWithTitle:parts[3] action:@selector(pick:)
                keyEquivalent:key ? [NSString stringWithFormat:@"%C", (unichar)(NSF1FunctionKey + key - 1)] : @""] : NSMenuItem.separatorItem;
            one.keyEquivalentModifierMask = 0;
            one.target = target;
            one.representedObject = parts[1];
            one.enabled = parts[1].length > 0;
            if (parts[0].intValue == 0) {
                [menu addItem:one];
                inner = nil;
            } else {
                if (!inner) {
                    inner = [NSMenu new];
                    inner.autoenablesItems = NO;
                    menu.itemArray.lastObject.submenu = inner;
                    menu.itemArray.lastObject.enabled = YES;
                }
                [inner addItem:one];
            }
        }
        item.menu = menu;
        return 1;
    }
}

/* The word of the entry that was picked, once. */
int64_t mluva_desktop_picked(uint8_t *out, size_t room) {
    int64_t length = picked ? give(picked, out, room) : 0;
    picked = nil;
    return length;
}
