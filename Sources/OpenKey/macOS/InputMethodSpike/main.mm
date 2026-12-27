// Phase 0 spike for Tinykey 3.0: can InputMethodKit type Vietnamese without underlined text?
// Uses the shipping engine unchanged. Not a product: no UI, settings are read from Tinykey 2.x.
//   ./build.sh            build + self-check
//   ./build.sh install    also copy to ~/Library/Input Methods and register
// Log (app ids and outcomes, never typed text): ~/Library/Logs/TinykeySpike.log
#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <InputMethodKit/InputMethodKit.h>
#include "Engine.h"
#include <string>
#include <deque>

// settings the engine expects the app to define
int vLanguage = 1, vInputType = 0, vCodeTable = 0, vCheckSpelling = 1, vUseModernOrthography = 0,
    vQuickTelex = 0, vSwitchKeyStatus = 0, vRestoreIfWrongSpelling = 0, vSendKeyStepByStep = 0,
    vUseSmartSwitchKey = 0, vUpperCaseFirstChar = 0, vTempOffSpelling = 0, vQuickStartConsonant = 0,
    vQuickEndConsonant = 0, vOtherLanguage = 0, vTempOffOpenKey = 0;

static vKeyHookState* pData;
static BOOL quiet = NO; // self-check

static void note(id client, NSString* what) {
    if (quiet) return;
    static NSFileHandle* file;
    if (!file) {
        NSString* path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs/TinykeySpike.log"];
        if (![NSFileManager.defaultManager fileExistsAtPath:path])
            [NSFileManager.defaultManager createFileAtPath:path contents:nil attributes:@{NSFilePosixPermissions: @0600}];
        file = [NSFileHandle fileHandleForWritingAtPath:path];
        [file seekToEndOfFile];
    }
    NSString* line = [NSString stringWithFormat:@"%@ %@ %@\n", NSDate.date, [client bundleIdentifier] ?: @"?", what];
    [file writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
}

// One engine for every client, so one typing state. `tail` is what we believe sits before the caret
// (direct mode) or the word being composed (marked mode).
enum Mode { Unknown, Direct, Marked };
static Mode mode = Unknown;
static std::u16string tail;
static NSInteger caret = -1; // where we expect the caret (direct mode); -1 = not known yet

// Electron and other multi-process apps answer with their text as it was a few keys ago. Keep the
// states we just left, to tell "running late" from "the caret moved".
struct Past { NSInteger caret; std::u16string tail; NSTimeInterval left; };
static std::deque<Past> past;
static NSTimeInterval now() { return NSProcessInfo.processInfo.systemUptime; }
static void leaveState() { past.push_front({caret, tail, now()}); if (past.size() > 12) past.pop_back(); }

static NSString* why;        // last refusal, numbers only: never typed text

static NSString* str(const std::u16string& s) { return [NSString stringWithCharacters:(const unichar*)s.data() length:s.size()]; }

static void resetTyping() {
    vKeyHandleEvent(vKeyEvent::Mouse, vKeyEventState::MouseDown, 0);
    tail.clear();
    past.clear();
    caret = -1;
    mode = Unknown;
}

static void showMarked(id client) {
    [client setMarkedText:str(tail) selectionRange:NSMakeRange(tail.size(), 0) replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
}
static void commitMarked(id client) {
    if (mode == Marked && !tail.empty())
        [client insertText:str(tail) replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
}

static Mode detect(id client) {
    if (![client supportsProperty:kTSMDocumentSupportDocumentAccessPropertyTag]) return Marked;
    return [client selectedRange].location == NSNotFound ? Marked : Direct;
}

static unichar decode(Uint32 c) {
    return (c & PURE_CHARACTER_MASK) || (c & CHAR_CODE_MASK) ? (unichar)c : keyCodeToCharacter(c);
}

static BOOL textBefore(id client, NSUInteger at, const std::u16string& want) {
    if (want.empty()) return YES;
    if (at < want.size()) return NO;
    NSString* got = [client attributedSubstringFromRange:NSMakeRange(at - want.size(), want.size())].string;
    // web editors may store a typed space as U+00A0
    return [[got stringByReplacingOccurrencesOfString:@"\u00a0" withString:@" "] isEqualToString:str(want)];
}
static std::u16string last(const std::u16string& s, size_t n) { return s.substr(s.size() - MIN(n, s.size())); }

// Where the caret really is, given what the app reports; -1 = the document isn't what we think it is.
static NSInteger trueCaret(id client, NSRange sel, size_t del, BOOL* late) {
    *late = NO;
    const BOOL matches = textBefore(client, sel.location, last(tail, del));
    if (matches && (caret < 0 || caret == (NSInteger)sel.location)) return sel.location;
    for (const Past& p : past) {
        if (now() - p.left > 0.5) break;
        const NSInteger off = p.caret < 0 ? 0 : (NSInteger)sel.location - p.caret;
        // an empty state proves nothing by its text, so it must be at the exact position
        if (p.caret < 0 || caret < 0 || (p.tail.empty() && off != 0) || !textBefore(client, sel.location, last(p.tail, 8))) continue;
        *late = YES;
        return caret + off;
    }
    return matches ? (NSInteger)sel.location : -1;
}

// Replace the last `del` characters before the caret. NO = refuse, see `why`.
static BOOL replaceDirect(id client, size_t del, const std::u16string& ins) {
    const NSRange sel = [client selectedRange];
    BOOL late = NO;
    const NSInteger at = sel.location == NSNotFound || tail.size() < del ? -1 : trueCaret(client, sel, del, &late);
    if (at < (NSInteger)del) {
        why = [NSString stringWithFormat:@"drift=%ld selected=%lu", caret < 0 || sel.location == NSNotFound ? 0L : (long)sel.location - (long)caret, (unsigned long)sel.length];
        if (sel.location != NSNotFound)
            for (const Past& p : past) // age in ms and how many trailing characters agree
                for (size_t n = MIN(p.tail.size(), (size_t)8); n > 0; n--)
                    if (textBefore(client, sel.location, last(p.tail, n))) { why = [why stringByAppendingFormat:@" [%.0fms %zu]", (now() - p.left) * 1000, n]; break; }
        return NO;
    }
    if (late) note(client, @"late");
    // a selection after the caret is inline autocomplete: typing replaces it, so do the same
    [client insertText:str(ins) replacementRange:NSMakeRange(at - del, del + (late ? 0 : sel.length))];
    leaveState();
    tail.erase(tail.size() - del);
    tail += ins;
    caret = at - del + ins.size();
    return YES;
}

static BOOL handleKey(NSEvent* event, id client) {
    const NSEventModifierFlags f = event.modifierFlags;
    if (f & (NSEventModifierFlagCommand | NSEventModifierFlagControl)) { // shortcut, not text
        commitMarked(client);
        resetTyping();
        return NO;
    }
    if (mode == Unknown) {
        mode = detect(client);
        note(client, mode == Direct ? @"mode direct" : @"mode marked");
    }
    NSString* bare = event.charactersIgnoringModifiers.lowercaseString;
    const Uint32 key = layoutKeyCode(bare.length == 1 ? [bare characterAtIndex:0] : 0, (f & NSEventModifierFlagShift) != 0, event.keyCode);
    const Uint16 code = key & CHAR_MASK;
    const bool other = f & (NSEventModifierFlagOption | NSEventModifierFlagFunction | NSEventModifierFlagNumericPad | NSEventModifierFlagHelp);
    vKeyHandleEvent(vKeyEvent::Keyboard, vKeyEventState::KeyDown, code,
                    key & CAPS_MASK ? 1 : (f & NSEventModifierFlagCapsLock ? 2 : 0), other || code == KEY_EMPTY);

    const std::u16string typed = [&] { // the text this key types by itself, if any
        NSString* s = event.characters;
        std::u16string t;
        if (s.length == 1) {
            unichar c = [s characterAtIndex:0];
            if (c >= 0x20 && c != 0x7F && (c < 0xF700 || c > 0xF8FF)) t = (char16_t)c;
        }
        return t;
    }();
    const bool isDelete = event.keyCode == kVK_Delete;
    const Byte result = pData->code;

    if (result == vDoNothing) {
        if (mode == Direct) {
            if (caret < 0) { NSRange sel = [client selectedRange]; if (sel.location != NSNotFound) caret = sel.location; }
            leaveState();
            if (isDelete) { if (!tail.empty()) tail.pop_back(); if (caret > 0) caret--; }
            else if (typed.empty()) { tail.clear(); past.clear(); caret = -1; } // arrows, Return, Tab…
            else { tail += typed; if (caret >= 0) caret++; }
            if (tail.size() > 512) tail.erase(0, 256);
            return NO; // the app types the key itself
        }
        if (isDelete && !tail.empty()) { tail.pop_back(); showMarked(client); return YES; }
        if (typed.size() == 1 && !other && ((typed[0] >= 'a' && typed[0] <= 'z') || (typed[0] >= 'A' && typed[0] <= 'Z')
                                            || (vInputType == vVNI && !tail.empty() && typed[0] >= '0' && typed[0] <= '9'))) {
            tail += typed;
            showMarked(client);
            return YES;
        }
        commitMarked(client); // word finished
        resetTyping();
        return NO;
    }

    // The engine wants `del` characters replaced by `ins`.
    size_t del = pData->backspaceCount;
    std::u16string ins;
    bool passKey = false;
    if (result == vReplaceMaro) {
        for (Uint32 c : pData->macroData) ins += (char16_t)decode(c);
    } else {
        for (int i = pData->newCharCount - 1; i >= 0; i--) ins += (char16_t)decode(pData->charData[i]);
    }
    if (result != vWillProcess) { // these also type the key that triggered them
        ins += typed;
        passKey = typed.empty(); // Return, Tab, arrows
    }
    if (result == vRestoreAndStartNewSession) startNewSession();

    if (mode == Direct) {
        if (!replaceDirect(client, del, ins)) {
            note(client, [NSString stringWithFormat:@"MISMATCH del=%zu tail=%zu %@", del, tail.size(), why]);
            resetTyping();
            return NO; // type the key as is rather than overwrite unknown text
        }
        note(client, @"replaced");
        if (passKey) { tail.clear(); caret = -1; }
        return !passKey;
    }
    if (tail.size() < del) { note(client, @"MISMATCH marked"); commitMarked(client); resetTyping(); return NO; }
    tail.erase(tail.size() - del);
    tail += ins;
    if (result == vWillProcess || result == vRestore) {
        const bool wordEnds = result == vRestore && (code == KEY_SPACE);
        if (!wordEnds) { showMarked(client); return YES; }
    }
    commitMarked(client);
    resetTyping();
    return !passKey;
}

@interface TinykeySpikeController : IMKInputController
@end
@implementation TinykeySpikeController
- (NSUInteger)recognizedEvents:(id)sender {
    // `defaults write io.github.frzzyone.inputmethod.tinykeyspike Flags -bool YES`: do lone ⌃/⌘ reach us?
    // Off by default because asking for more than key-downs turns off IMK's own click handling.
    return NSEventMaskKeyDown | ([NSUserDefaults.standardUserDefaults boolForKey:@"Flags"] ? NSEventMaskFlagsChanged : 0);
}
- (BOOL)handleEvent:(NSEvent*)event client:(id)sender {
    if (event.type == NSEventTypeFlagsChanged) { note(sender, @"flagsChanged received"); return NO; }
    return event.type == NSEventTypeKeyDown && handleKey(event, sender);
}
- (void)activateServer:(id)sender { resetTyping(); }
- (void)deactivateServer:(id)sender { commitMarked(sender); resetTyping(); }
- (void)commitComposition:(id)sender { commitMarked(sender); resetTyping(); }
@end

// ---- self-check: the real engine against a fake text field
@interface FakeClient : NSObject
@property NSMutableString* text;
@property NSRange sel, marked;
@property BOOL access;
@property NSUInteger lag; // reads answer with the state this many edits ago
@property NSMutableArray* past;
@property BOOL nbsp; // stores spaces as U+00A0, like some web editors
@end
@implementation FakeClient
- (instancetype)init { self = [super init]; _text = [NSMutableString new]; _marked = NSMakeRange(NSNotFound, 0); _access = YES; _past = [NSMutableArray new]; return self; }
- (NSArray*)seen { return _past.count == 0 || _lag == 0 ? @[_text, @(_sel.location), @(_sel.length)] : _past[_past.count > _lag ? _past.count - _lag : 0]; }
- (void)remember { [_past addObject:@[_text.copy, @(_sel.location), @(_sel.length)]]; }
- (NSString*)bundleIdentifier { return @"fake"; }
- (BOOL)supportsProperty:(TSMDocumentPropertyTag)p { return _access; }
- (NSRange)selectedRange { NSArray* s = self.seen; return NSMakeRange([s[1] unsignedIntegerValue], [s[2] unsignedIntegerValue]); }
- (NSAttributedString*)attributedSubstringFromRange:(NSRange)r {
    NSString* t = self.seen[0];
    return NSMaxRange(r) <= t.length ? [[NSAttributedString alloc] initWithString:[t substringWithRange:r]] : nil;
}
- (void)insertText:(id)s replacementRange:(NSRange)r {
    if (_nbsp) s = [s stringByReplacingOccurrencesOfString:@" " withString:@"\u00a0"];
    [self remember];
    if (!_access || r.location == NSNotFound) r = _marked.location != NSNotFound ? _marked : _sel; // like a real app without document access
    [_text replaceCharactersInRange:r withString:s];
    _sel = NSMakeRange(r.location + [s length], 0);
    _marked = NSMakeRange(NSNotFound, 0);
}
- (void)setMarkedText:(id)s selectionRange:(NSRange)sr replacementRange:(NSRange)r {
    NSRange at = _marked.location != NSNotFound ? _marked : _sel;
    [_text replaceCharactersInRange:at withString:s];
    _marked = [s length] ? NSMakeRange(at.location, [s length]) : NSMakeRange(NSNotFound, 0);
    _sel = NSMakeRange(at.location + [s length], 0);
}
- (void)type:(NSString*)keys {
    static NSString* const order = @"asdfhgzxcv\0bqweryt123465=97-80]ou[ip\rlj'k;\\,/nm.\t ";
    for (NSUInteger i = 0; i < keys.length; i++) {
        NSString* c = [keys substringWithRange:NSMakeRange(i, 1)];
        BOOL shift = ![c.lowercaseString isEqualToString:c];
        unichar ch = [c characterAtIndex:0];
        NSUInteger code = ch == '<' ? kVK_Delete : [order rangeOfString:c.lowercaseString].location;
        if (ch == '<') c = @"\x7f";
        NSEvent* e = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:shift ? NSEventModifierFlagShift : 0
            timestamp:0 windowNumber:0 context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:code];
        if (handleKey(e, self)) continue;
        if (ch != '<') [self insertText:c replacementRange:NSMakeRange(NSNotFound, 0)];
        else if (_sel.length) [self insertText:@"" replacementRange:_sel];
        else if (_sel.location) { [self remember]; [_text deleteCharactersInRange:NSMakeRange(_sel.location - 1, 1)]; _sel.location--; }
    }
}
@end

static int selfCheck() {
    quiet = YES;
    __block int bad = 0;
    void (^expect)(NSString*, NSString*, NSString*) = ^(NSString* what, NSString* got, NSString* want) {
        if (![got isEqualToString:want]) { bad++; printf("FAIL %s: got \"%s\", want \"%s\"\n", what.UTF8String, got.UTF8String, want.UTF8String); }
    };
    for (NSNumber* access in @[@YES, @NO]) {
        NSString* m = access.boolValue ? @"direct" : @"marked";
        NSArray* cases = @[@[@"tieengs vieejt ", @"tiếng việt "], @[@"Ddawsk Lawsk ", @"Đắk Lắk "], @[@"nguwowif, ddi. ", @"người, đi. "],
                           @[@"ass ", @"as "], @[@"ddawks ", @"đăks "], @[@"hoaf<< ", @"h "], @[@"toi<<<<<vieet ", @"viêt "], @[@"ko ", @"không "], @[@"a1b2 ", @"a1b2 "]];
        for (NSArray* c in cases) {
            resetTyping();
            FakeClient* k = [FakeClient new];
            k.access = access.boolValue;
            [k type:c[0]];
            expect([NSString stringWithFormat:@"%@ %@", m, c[0]], k.text, c[1]);
        }
    }
    // the user clicks elsewhere mid-word: never overwrite text we didn't type
    resetTyping();
    FakeClient* k = [FakeClient new];
    [k.text setString:@"xyz "]; k.sel = NSMakeRange(4, 0);
    [k type:@"tie"]; k.sel = NSMakeRange(2, 0); [k type:@"e"];
    expect(@"moved caret", k.text, @"xyez tie");
    // inline autocomplete: the suggestion after the caret is replaced, as if typed over
    resetTyping();
    k = [FakeClient new];
    [k type:@"vie"]; [k.text appendString:@"w.com"]; k.sel = NSMakeRange(3, 5); [k type:@"e"];
    expect(@"autocomplete", k.text, @"viê");
    // fast typing into an app that reports its text late (Electron)
    for (NSUInteger lag = 0; lag <= 3; lag++)
        for (NSArray* c in @[@[@"thiss ", @"this "], @[@"tieengs vieejt ", @"tiếng việt "], @[@"nguwowif ", @"người "], @[@"hoaf<<oas ", @"hóa "]]) {
            resetTyping();
            FakeClient* late = [FakeClient new];
            late.lag = lag;
            [late type:c[0]];
            expect([NSString stringWithFormat:@"lag %lu %@", (unsigned long)lag, c[0]], late.text, c[1]);
        }
    for (NSUInteger lag = 0; lag <= 2; lag++)
        for (NSArray* c in @[@[@"xin go noww", @"xin go now"], @[@"xem all thiss", @"xem all this"], @[@"an tieengs ", @"an tiếng "]]) {
            resetTyping();
            FakeClient* web = [FakeClient new];
            web.lag = lag; web.nbsp = YES;
            [web type:c[0]];
            expect([NSString stringWithFormat:@"nbsp lag %lu %@", (unsigned long)lag, c[0]], [web.text stringByReplacingOccurrencesOfString:@"\u00a0" withString:@" "], c[1]);
        }
    puts(bad ? "SpikeCheck FAILED" : "SpikeCheck OK");
    return bad != 0;
}

static void loadSettings() { // Tinykey 2.x's own, read only
    NSDictionary* d = [NSUserDefaults.standardUserDefaults persistentDomainForName:@"io.github.frzzyone.tinykey"];
    const struct { NSString* key; int* var; } vars[] = {
        {@"InputType", &vInputType}, {@"Spelling", &vCheckSpelling}, {@"ModernOrthography", &vUseModernOrthography},
        {@"QuickTelex", &vQuickTelex}, {@"RestoreIfInvalidWord", &vRestoreIfWrongSpelling}, {@"UpperCaseFirstChar", &vUpperCaseFirstChar},
        {@"vQuickStartConsonant", &vQuickStartConsonant}, {@"vQuickEndConsonant", &vQuickEndConsonant},
    };
    for (auto& v : vars) if (d[v.key]) *v.var = [d[v.key] intValue];
    NSData* macros = d[@"macroData"];
    initMacroMap((const Byte*)macros.bytes, (int)macros.length);
}

static int registerSource() {
    OSStatus s = TISRegisterInputSource((__bridge CFURLRef)NSBundle.mainBundle.bundleURL);
    NSArray* list = CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)@{(__bridge id)kTISPropertyBundleID: NSBundle.mainBundle.bundleIdentifier}, true));
    printf("register: %d, input sources visible to macOS: %lu\n", (int)s, (unsigned long)list.count);
    for (id src in list) {
        OSStatus e = TISEnableInputSource((__bridge TISInputSourceRef)src);
        printf("  %s enable: %d\n", [(__bridge NSString*)TISGetInputSourceProperty((__bridge TISInputSourceRef)src, kTISPropertyInputSourceID) UTF8String], (int)e);
    }
    return s != noErr || list.count == 0;
}

int main(int argc, const char* argv[]) {
    @autoreleasepool {
        pData = (vKeyHookState*)vKeyInit();
        if (argc > 1 && !strcmp(argv[1], "--check")) {
            initMacroMap(nullptr, 0);
            addMacro("ko", "không");
            vSetCheckSpelling();
            return selfCheck();
        }
        if (argc > 1 && !strcmp(argv[1], "--register")) return registerSource();
        loadSettings();
        vSetCheckSpelling();
        [NSApplication sharedApplication];
        static IMKServer* server;
        server = [[IMKServer alloc] initWithName:NSBundle.mainBundle.infoDictionary[@"InputMethodConnectionName"]
                                bundleIdentifier:NSBundle.mainBundle.bundleIdentifier];
        note(nil, server ? @"server started" : @"SERVER FAILED");
        [NSApp run];
    }
}
