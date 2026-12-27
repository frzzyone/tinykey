// Turns the engine's answers into edits of the client's text. No simulated keys, no Accessibility.
#import "Typing.h"
#import <Carbon/Carbon.h>
#include "Engine.h"
#include <string>
#include <deque>

// settings the engine expects the app to define
int vLanguage = 1, vInputType = 0, vCodeTable = 0, vCheckSpelling = 1, vUseModernOrthography = 0,
    vQuickTelex = 0, vSwitchKeyStatus = 0, vRestoreIfWrongSpelling = 0, vSendKeyStepByStep = 0,
    vUseSmartSwitchKey = 0, vUpperCaseFirstChar = 0, vTempOffSpelling = 0, vQuickStartConsonant = 0,
    vQuickEndConsonant = 0, vOtherLanguage = 0, vTempOffOpenKey = 0;

static vKeyHookState* pData;
void typingInit() {
    pData = (vKeyHookState*)vKeyInit();
    vSetCheckSpelling();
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
    for (const bool exact : {true, false}) // two past states can end alike: one at this very position wins
        for (const Past& p : past) {
            if (now() - p.left > 0.5) break;
            const NSInteger off = p.caret < 0 ? 0 : (NSInteger)sel.location - p.caret;
            // an empty state proves nothing by its text, so it must be at the exact position
            if (p.caret < 0 || caret < 0 || ((exact || p.tail.empty()) && off != 0) || !textBefore(client, sel.location, last(p.tail, 8))) continue;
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
    if (late) typingLog(client, @"late");
    // a selection after the caret is inline autocomplete: typing replaces it, so do the same
    [client insertText:str(ins) replacementRange:NSMakeRange(at - del, del + (late ? 0 : sel.length))];
    caret = at; // may have been unknown until now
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
        typingLog(client, mode == Direct ? @"mode direct" : @"mode marked");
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
            typingLog(client, [NSString stringWithFormat:@"MISMATCH del=%zu tail=%zu %@", del, tail.size(), why]);
            resetTyping();
            return NO; // type the key as is rather than overwrite unknown text
        }
        typingLog(client, @"replaced");
        if (passKey) { tail.clear(); caret = -1; }
        return !passKey;
    }
    if (tail.size() < del) { typingLog(client, @"MISMATCH marked"); commitMarked(client); resetTyping(); return NO; }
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

static __weak id owner;
static id field; // the owner's client, so that a word still being composed isn't lost on a switch

static void finish() {
    commitMarked(field);
    resetTyping();
}
void typingBegin(id newOwner, id client) {
    finish();
    owner = newOwner;
    field = client;
}
BOOL typingKey(id from, NSEvent* event, id client) {
    if (from != owner) typingBegin(from, client);
    field = client;
    return handleKey(event, client);
}
void typingEnd(id from) {
    if (from != owner) return;
    finish();
    owner = field = nil;
}
void typingSetStyle(int inputType) {
    if (inputType == vInputType) return;
    finish();
    vInputType = inputType;
}
