#import <Carbon/Carbon.h>
#import "../ModernKey/OpenKeyManager.h"

static const int64_t originalMarker = 0x544b4f52;
static const int64_t replacementMarker = 0x544b5250;
static const CGEventMask testEventMask = CGEventMaskBit(kCGEventKeyDown);

typedef struct {
    int originalsAtHead;
    int replacementsAtHead;
    int originalsAtTail;
    int replacementsAtTail;
} Observation;

void OpenKeyInit(void) {}

// Exercise the production tap with the same posting and swallowing used for composition.
CGEventRef OpenKeyCallback(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    if (type != kCGEventKeyDown || CGEventGetIntegerValueField(event, kCGEventSourceUserData) != originalMarker) {
        return event;
    }
    CGEventRef replacement = CGEventCreateKeyboardEvent(NULL, kVK_F20, true);
    if (replacement) {
        CGEventSetIntegerValueField(replacement, kCGEventSourceUserData, replacementMarker);
        CGEventTapPostEvent(proxy, replacement);
        CFRelease(replacement);
    }
    return NULL;
}

static CGEventRef ObserveHead(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    if (type == kCGEventKeyDown) {
        Observation *observation = context;
        int64_t marker = CGEventGetIntegerValueField(event, kCGEventSourceUserData);
        observation->originalsAtHead += marker == originalMarker;
        observation->replacementsAtHead += marker == replacementMarker;
    }
    return event;
}

static CGEventRef ObserveTail(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    if (type == kCGEventKeyDown) {
        Observation *observation = context;
        int64_t marker = CGEventGetIntegerValueField(event, kCGEventSourceUserData);
        observation->originalsAtTail += marker == originalMarker;
        observation->replacementsAtTail += marker == replacementMarker;
        if (marker == originalMarker || marker == replacementMarker) {
            return NULL;
        }
    }
    return event;
}

static void InstallTap(CFMachPortRef tap) {
    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, tap, 0);
    CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopCommonModes);
    CFRelease(source);
}

static BOOL CheckOrder(BOOL tinyKeyFirst) {
    Observation observation = {0};
    if (tinyKeyFirst) [OpenKeyManager initEventTap];
    CFMachPortRef head = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap,
                                        kCGEventTapOptionListenOnly, testEventMask, ObserveHead, &observation);
    if (!tinyKeyFirst) [OpenKeyManager initEventTap];
    CFMachPortRef tail = CGEventTapCreate(kCGSessionEventTap, kCGTailAppendEventTap,
                                        kCGEventTapOptionDefault, testEventMask, ObserveTail, &observation);
    CGEventRef original = CGEventCreateKeyboardEvent(NULL, kVK_F20, true);
    BOOL ready = head && tail && original && [OpenKeyManager isInited];
    if (ready) {
        InstallTap(head);
        InstallTap(tail);
        CGEventSetIntegerValueField(original, kCGEventSourceUserData, originalMarker);
        CGEventPost(kCGSessionEventTap, original);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 2.0, false);
    } else {
        fprintf(stderr, "Could not create test event or taps. Check Accessibility and Input Monitoring.\n");
    }

    if (original) CFRelease(original);
    if (tail) { CFMachPortInvalidate(tail); CFRelease(tail); }
    if (head) { CFMachPortInvalidate(head); CFRelease(head); }
    [OpenKeyManager stopEventTap];

    BOOL passed = ready && observation.originalsAtHead == 1 &&
        observation.replacementsAtHead == 0 && observation.originalsAtTail == 0 &&
        observation.replacementsAtTail == 1;
    printf("%s first: head originals=%d replacements=%d, tail originals=%d replacements=%d (%s)\n",
           tinyKeyFirst ? "TinyKey" : "Monitor", observation.originalsAtHead,
           observation.replacementsAtHead, observation.originalsAtTail,
           observation.replacementsAtTail, passed ? "PASS" : "FAIL");
    return passed;
}

int main(void) {
    @autoreleasepool {
        BOOL tinyKeyFirst = CheckOrder(YES);
        BOOL monitorFirst = CheckOrder(NO);
        return tinyKeyFirst && monitorFirst ? EXIT_SUCCESS : EXIT_FAILURE;
    }
}
