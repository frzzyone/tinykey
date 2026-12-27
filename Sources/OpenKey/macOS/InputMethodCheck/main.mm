// The real engine and Typing.mm against a fake text field. Run from Sources/OpenKey/macOS:
//   clang++ -std=c++17 -fobjc-arc -fsanitize=address -Wno-deprecated-declarations -I../engine -IInputMethod ../engine/*.cpp InputMethod/Typing.mm InputMethodCheck/main.mm -framework Cocoa -framework Carbon -o /tmp/tc && /tmp/tc
#import "Typing.h"
#import <Carbon/Carbon.h>
#include "Engine.h"

void typingLog(id, NSString*) {}

@interface FakeClient : NSObject
@property NSMutableString* text;
@property NSRange sel, marked;
@property BOOL access;
@property NSUInteger lag; // reads answer with the state this many edits ago
@property NSMutableArray* past;
@property BOOL dvorak;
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
    // characters by key code
    NSString* order = _dvorak ? @"aoeudi;qjk\0x',.pfy123465]97[80=rg/cl\rnh-ts\\wzbmv\t "
                              : @"asdfhgzxcv\0bqweryt123465=97-80]ou[ip\rlj'k;\\,/nm.\t ";
    NSAssert(order.length == 50 && [order characterAtIndex:kVK_Space] == ' ' && [order characterAtIndex:kVK_Tab] == '\t', @"key table");
    for (NSUInteger i = 0; i < keys.length; i++) {
        NSString* c = [keys substringWithRange:NSMakeRange(i, 1)];
        BOOL shift = ![c.lowercaseString isEqualToString:c];
        unichar ch = [c characterAtIndex:0];
        NSUInteger code = ch == '<' ? kVK_Delete : [order rangeOfString:c.lowercaseString].location;
        if (ch == '<') c = @"\x7f";
        NSEvent* e = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:shift ? NSEventModifierFlagShift : 0
            timestamp:0 windowNumber:0 context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:code];
        if (typingKey(self, e, self)) continue;
        if (ch != '<') [self insertText:c replacementRange:NSMakeRange(NSNotFound, 0)];
        else if (_sel.length) [self insertText:@"" replacementRange:_sel];
        else if (_sel.location) { [self remember]; [_text deleteCharactersInRange:NSMakeRange(_sel.location - 1, 1)]; _sel.location--; }
    }
}
@end

int main() {
    typingInit();
    initMacroMap(nullptr, 0);
    addMacro("ko", "không");
    __block int bad = 0;
    void (^expect)(NSString*, NSString*, NSString*) = ^(NSString* what, NSString* got, NSString* want) {
        if (![got isEqualToString:want]) { bad++; printf("FAIL %s: got \"%s\", want \"%s\"\n", what.UTF8String, got.UTF8String, want.UTF8String); }
    };
    for (NSNumber* access in @[@YES, @NO]) {
        NSString* m = access.boolValue ? @"direct" : @"marked";
        NSArray* cases = @[@[@"tieengs vieejt ", @"tiếng việt "], @[@"Ddawsk Lawsk ", @"Đắk Lắk "], @[@"nguwowif, ddi. ", @"người, đi. "],
                           @[@"ass ", @"as "], @[@"ddawks ", @"đăks "], @[@"hoaf<< ", @"h "], @[@"toi<<<<<vieet ", @"viêt "], @[@"ko ", @"không "], @[@"a1b2 ", @"a1b2 "]];
        for (NSArray* c in cases) {
            typingBegin(nil, nil);
            FakeClient* k = [FakeClient new];
            k.access = access.boolValue;
            [k type:c[0]];
            expect([NSString stringWithFormat:@"%@ %@", m, c[0]], k.text, c[1]);
        }
    }
    // the user clicks elsewhere mid-word: never overwrite text we didn't type
    typingBegin(nil, nil);
    FakeClient* k = [FakeClient new];
    [k.text setString:@"xyz "]; k.sel = NSMakeRange(4, 0);
    [k type:@"tie"]; k.sel = NSMakeRange(2, 0); [k type:@"e"];
    expect(@"moved caret", k.text, @"xyez tie");
    // inline autocomplete: the suggestion after the caret is replaced, as if typed over
    typingBegin(nil, nil);
    k = [FakeClient new];
    [k type:@"vie"]; [k.text appendString:@"w.com"]; k.sel = NSMakeRange(3, 5); [k type:@"e"];
    expect(@"autocomplete", k.text, @"viê");
    // fast typing into an app that reports its text late (Electron)
    for (NSUInteger lag = 0; lag <= 3; lag++)
        for (NSArray* c in @[@[@"thiss ", @"this "], @[@"tieengs vieejt ", @"tiếng việt "], @[@"nguwowif ", @"người "], @[@"hoaf<<oas ", @"hóa "]]) {
            typingBegin(nil, nil);
            FakeClient* late = [FakeClient new];
            late.lag = lag;
            [late type:c[0]];
            expect([NSString stringWithFormat:@"lag %lu %@", (unsigned long)lag, c[0]], late.text, c[1]);
        }
    for (NSUInteger lag = 0; lag <= 2; lag++)
        for (NSArray* c in @[@[@"xin go noww", @"xin go now"], @[@"xem all thiss", @"xem all this"], @[@"an tieengs ", @"an tiếng "]]) {
            typingBegin(nil, nil);
            FakeClient* web = [FakeClient new];
            web.lag = lag; web.nbsp = YES;
            [web type:c[0]];
            expect([NSString stringWithFormat:@"nbsp lag %lu %@", (unsigned long)lag, c[0]], [web.text stringByReplacingOccurrencesOfString:@"\u00a0" withString:@" "], c[1]);
        }
    // each typing style, on QWERTY and on Dvorak
    for (NSNumber* dvorak in @[@NO, @YES])
        for (NSNumber* access in @[@YES, @NO])
            for (NSArray* c in @[@[@(vTelex), @"tieengs vieejt wng a, a. ", @"tiếng việt ưng a, a. "], @[@(vVNI), @"tie61ng vie65t d9a81k 12 ", @"tiếng việt đắk 12 "],
                                 @[@(vSimpleTelex1), @"tieengs vieejt ddawsk nguwowif w [ ", @"tiếng việt đắk người w [ "],
                                 @[@(vSimpleTelex2), @"tieengs vieejt ddawsk nguwowif [ ", @"tiếng việt đắk người [ "]]) {
                FakeClient* f = [FakeClient new];
                f.dvorak = dvorak.boolValue; f.access = access.boolValue;
                typingSetStyle([c[0] intValue]);
                [f type:c[1]];
                expect([NSString stringWithFormat:@"style %@ dvorak %@ access %@", c[0], dvorak, access], f.text, c[2]);
            }
    // the difference to look for when testing by hand
    for (NSArray* c in @[@[@(vTelex), @"ư "], @[@(vSimpleTelex1), @"w "]]) {
        FakeClient* f = [FakeClient new];
        typingSetStyle([c[0] intValue]);
        [f type:@"w "];
        expect([NSString stringWithFormat:@"w in style %@", c[0]], f.text, c[1]);
    }
    typingSetStyle(vTelex);

    // two fields: the old one's late goodbye must not disturb the new one, and no typed text is lost
    for (NSNumber* access in @[@YES, @NO]) {
        FakeClient *a = [FakeClient new], *b = [FakeClient new];
        a.access = b.access = access.boolValue;
        typingBegin(a, a); [a type:@"vie"];
        typingBegin(b, b); [b type:@"vie"];
        typingEnd(a);
        [b type:@"ejt e"]; [a type:@" to"]; // b is still mid-word
        typingEnd(b);
        [a type:@"i "];
        expect(@"two fields, old", a.text, @"vie toi ");
        expect(@"two fields, new", b.text, @"việt e");
        [a type:@"vie"]; typingSetStyle(vVNI); [a type:@"e6 "]; typingSetStyle(vTelex);
        expect(@"style changed mid-word", a.text, @"vie toi vieê ");
    }

    // random typing: an app that reports late must end up with the same text as one that doesn't
    srand(1);
    for (int n = 0; n < 3000; n++) {
        NSMutableString* keys = [NSMutableString new];
        for (int i = rand() % 14 + 2; i > 0; i--) [keys appendFormat:@"%c", "aaeooouuwwdsfjhntgi  <<"[rand() % 23]];
        NSString* want = nil;
        for (NSUInteger lag = 0; lag <= 3; lag++) {
            typingBegin(nil, nil);
            FakeClient* c = [FakeClient new];
            c.lag = lag;
            [c type:keys];
            if (!lag) want = c.text; else expect([NSString stringWithFormat:@"random lag %lu %@", (unsigned long)lag, keys], c.text, want);
        }
    }
    puts(bad ? "TypingCheck FAILED" : "TypingCheck OK");
    return bad != 0;
}

