// Tinykey 3: Tinykey as a macOS input method. Settings and macros still come from Tinykey 2.x, read only.
#import <InputMethodKit/InputMethodKit.h>
#import <Carbon/Carbon.h>
#import "Typing.h"
#include "Engine.h"

// The last part of each input mode id in Info.plist, in vInputType order.
static NSArray<NSString*>* const kStyles = @[@"telex", @"vni", @"simpletelex1", @"simpletelex2"];

static NSDictionary* settings2x() {
    return [NSUserDefaults.standardUserDefaults persistentDomainForName:@"io.github.frzzyone.tinykey"];
}

static void loadSettings() {
    NSDictionary* d = settings2x();
    const struct { NSString* key; int* var; } vars[] = {
        {@"Spelling", &vCheckSpelling}, {@"ModernOrthography", &vUseModernOrthography}, {@"QuickTelex", &vQuickTelex},
        {@"RestoreIfInvalidWord", &vRestoreIfWrongSpelling}, {@"UpperCaseFirstChar", &vUpperCaseFirstChar},
        {@"vQuickStartConsonant", &vQuickStartConsonant}, {@"vQuickEndConsonant", &vQuickEndConsonant},
    };
    for (auto& v : vars) if (d[v.key]) *v.var = [d[v.key] intValue];
    vSetCheckSpelling();
    NSData* macros = d[@"macroData"];
    initMacroMap((const Byte*)macros.bytes, (int)macros.length);
}

// ponytail: a plain file for testing 3.0, since Tinykey 2.x can type the same text; remove before the beta.
void typingLog(id client, NSString* what) {
    static NSFileHandle* file;
    if (!file) {
        NSString* path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs/Tinykey3.log"];
        if (![NSFileManager.defaultManager fileExistsAtPath:path])
            [NSFileManager.defaultManager createFileAtPath:path contents:nil attributes:@{NSFilePosixPermissions: @0600}];
        file = [NSFileHandle fileHandleForWritingAtPath:path];
        [file seekToEndOfFile];
    }
    NSString* line = [NSString stringWithFormat:@"%@ %@ %@\n", NSDate.date, [client bundleIdentifier] ?: @"-", what];
    [file writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
}

@interface TinykeyController : IMKInputController
@end
@implementation TinykeyController
- (BOOL)handleEvent:(NSEvent*)event client:(id)sender {
    return event.type == NSEventTypeKeyDown && typingKey(self, event, sender);
}
- (void)activateServer:(id)sender {
    typingBegin(self, sender);
    loadSettings(); // this process lives as long as the login session, so pick up changes made in 2.x
}
- (void)deactivateServer:(id)sender { typingEnd(self); }
- (void)commitComposition:(id)sender { typingEnd(self); }
- (void)setValue:(id)value forTag:(long)tag client:(id)sender {
    if (tag == kTextServiceInputModePropertyTag && [value isKindOfClass:NSString.class]) {
        const NSUInteger style = [kStyles indexOfObject:[value pathExtension]];
        typingLog(sender, [@"style " stringByAppendingString:[value pathExtension]]);
        if (style != NSNotFound) typingSetStyle((int)style);
    }
    [super setValue:value forTag:tag client:sender];
}
@end

static NSString* sourceID(id source) {
    return (__bridge NSString*)TISGetInputSourceProperty((__bridge TISInputSourceRef)source, kTISPropertyInputSourceID);
}
static BOOL isOn(id source) {
    return CFBooleanGetValue((CFBooleanRef)TISGetInputSourceProperty((__bridge TISInputSourceRef)source, kTISPropertyInputSourceIsEnabled));
}

// Each sandboxed app keeps its own list of input methods and never notices a new one, even after a restart.
// Without that file it makes a new list, running apps as soon as they hear about the registration below.
static void clearInputLists(NSString* caches) {
    NSFileManager* fm = NSFileManager.defaultManager;
    for (NSString* app in [fm contentsOfDirectoryAtPath:caches error:nil])
        for (NSString* name in @[@"com.apple.IntlDataCache.le", @"com.apple.IntlDataCache.le.kbdx"])
            [fm removeItemAtPath:[NSString pathWithComponents:@[caches, app, name]] error:nil];
}

// Tells macOS about the app. The first time, asks for only the typing style used in 2.x; never selects it.
// Turning a style on makes System Settings ask the user, so it can still be off when this returns.
static int registerSource() {
    char caches[PATH_MAX];
    if (confstr(_CS_DARWIN_USER_CACHE_DIR, caches, sizeof caches)) clearInputLists(@(caches));
    const OSStatus status = TISRegisterInputSource((__bridge CFURLRef)NSBundle.mainBundle.bundleURL);
    NSString* bundle = NSBundle.mainBundle.bundleIdentifier;
    NSArray* (^list)() = ^{ return (NSArray*)CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)@{(__bridge id)kTISPropertyBundleID: bundle}, true)); };
    NSArray* sources = list();
    BOOL first = YES; // registering alone turns on the default style, but not the app's own entry
    for (id s in sources) if ([sourceID(s) isEqualToString:bundle] && isOn(s)) first = NO;
    if (first) {
        NSString* style = kStyles[MIN(MAX([settings2x()[@"InputType"] intValue], 0), 3)];
        for (id s in sources) if ([sourceID(s) isEqualToString:bundle]) TISEnableInputSource((__bridge TISInputSourceRef)s);
        for (id s in sources) {
            if ([sourceID(s) isEqualToString:bundle]) continue;
            if ([sourceID(s).pathExtension isEqualToString:style]) TISEnableInputSource((__bridge TISInputSourceRef)s);
            else TISDisableInputSource((__bridge TISInputSourceRef)s);
        }
    }
    printf("register: %d\n", (int)status);
    sources = list();
    for (id s in sources) printf("  %s %s\n", isOn(s) ? "on " : "off", sourceID(s).UTF8String);
    return status != noErr || sources.count == 0;
}

static int run(NSString* tool, NSArray<NSString*>* arguments) {
    NSTask* task = [NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:tool] arguments:arguments error:nil terminationHandler:nil];
    [task waitUntilExit];
    return task ? task.terminationStatus : -1;
}

// Copies this app into ~/Library/Input Methods, replacing an older copy, and registers it from there.
static BOOL installSelf() {
    NSFileManager* fm = NSFileManager.defaultManager;
    NSURL* folder = [fm URLForDirectory:NSInputMethodsDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:nil];
    NSURL* temp = folder ? [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:folder create:YES error:nil] : nil;
    if (!temp) return NO;
    NSURL* app = [folder URLByAppendingPathComponent:@"Tinykey3.app"];
    NSURL* copy = [temp URLByAppendingPathComponent:@"Tinykey3.app"];
    // Opening the download already passed Gatekeeper; a copy still marked as downloaded would run from a
    // temporary folder, where it can't tell that it is installed. codesign: ditto hides files it couldn't copy.
    run(@"/usr/bin/ditto", @[NSBundle.mainBundle.bundlePath, copy.path]);
    run(@"/usr/bin/xattr", @[@"-dr", @"com.apple.quarantine", copy.path]);
    BOOL ok = run(@"/usr/bin/codesign", @[@"--verify", @"--strict", copy.path]) == 0;
    if (ok) {
        [fm removeItemAtURL:app error:nil];
        ok = [fm moveItemAtURL:copy toURL:app error:nil];
    }
    [fm removeItemAtURL:temp error:nil];
    if (!ok) return NO;
    for (NSRunningApplication* old in [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier])
        if (old.processIdentifier != getpid()) [old forceTerminate]; // macOS starts the new copy when it's needed
    return run([app.path stringByAppendingPathComponent:@"Contents/MacOS/Tinykey3"], @[@"--register"]) == 0;
}

static BOOL ask(NSString* title, NSString* text, NSArray<NSString*>* buttons) {
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = text;
    for (NSString* b in buttons) [alert addButtonWithTitle:b];
    alert.window.level = NSStatusWindowLevel;
    return [alert runModal] == NSAlertFirstButtonReturn;
}

// The user opened the download.
static int offerInstall() {
    [NSApplication sharedApplication];
    if (!ask(@"Cài Tinykey 3?", @"Tinykey 3 sẽ được chép vào thư mục Input Methods của bạn. Nếu macOS hỏi, hãy bấm Allow (Cho phép), rồi chọn Tinykey trong menu bàn phím.", @[@"Cài đặt", @"Huỷ"])) return 0;
    if (installSelf()) return 0;
    ask(@"Chưa cài được Tinykey 3", @"Hãy thử mở lại Tinykey 3. Nếu vẫn lỗi, hãy đăng xuất khỏi máy Mac rồi đăng nhập lại và thử lần nữa.", @[@"OK"]);
    return 1;
}

int main(int argc, const char* argv[]) {
    @autoreleasepool {
        if (argc > 1 && !strcmp(argv[1], "--register")) return registerSource();
        if (argc > 1 && !strcmp(argv[1], "--install")) return installSelf() ? 0 : 1;
        if (![NSBundle.mainBundle.bundlePath.stringByDeletingLastPathComponent.lastPathComponent isEqualToString:@"Input Methods"]) return offerInstall();
        typingInit();
        loadSettings();
        [NSApplication sharedApplication];
        static IMKServer* server;
        server = [[IMKServer alloc] initWithName:NSBundle.mainBundle.infoDictionary[@"InputMethodConnectionName"]
                                bundleIdentifier:NSBundle.mainBundle.bundleIdentifier];
        typingLog(nil, server ? @"server started" : @"SERVER FAILED");
        [NSApp run];
    }
}
