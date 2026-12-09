// Engine checks. Run from Sources/OpenKey:
//   clang++ -std=c++17 -fsanitize=address -Iengine engine/*.cpp macOS/EngineCheck/main.cpp -o /tmp/ec && /tmp/ec
#include "Engine.h"
#include <cassert>
#include <cstdio>

// settings the engine expects the app to define
int vLanguage = 1, vInputType = 0, vCodeTable = 0, vCheckSpelling = 1, vUseModernOrthography = 1,
    vQuickTelex = 0, vSwitchKeyStatus = 0, vRestoreIfWrongSpelling = 0, vSendKeyStepByStep = 0,
    vUseSmartSwitchKey = 1, vUpperCaseFirstChar = 0, vTempOffSpelling = 0, vQuickStartConsonant = 0,
    vQuickEndConsonant = 0, vOtherLanguage = 1, vTempOffOpenKey = 0;

static size_t count() { vector<vector<Uint32>> k; vector<string> n, c; getAllMacro(k, n, c); return n.size(); }

int main() {
    vKeyInit();

    // Macro store: oversized entries are refused, so the saved data always round-trips.
    initMacroMap(nullptr, 0);
    assert(addMacro("ko", "không"));
    assert(!addMacro(string(256, 'a'), "x"));          // name over 1-byte length
    assert(addMacro(string(255, 'a'), "x"));
    assert(!addMacro("big", string(65536, 'x')));      // content over 2-byte length
    assert(!addMacro("", "x"));
    vector<Byte> saved;
    getMacroSaveData(saved);
    initMacroMap(saved.data(), (int)saved.size());
    assert(count() == 2 && hasMacro("ko"));

    // A damaged store loads what fits and never reads past the buffer (ASan would abort).
    for (int cut = 0; cut < (int)saved.size(); cut++)
        initMacroMap(saved.data(), cut);
    Byte lying[] = {0x05, 0x00, 0xFF, 'a'};            // claims 5 macros and a 255-byte name
    initMacroMap(lying, sizeof(lying));
    assert(count() == 0);

    // After a language switch (RequestNewSession), Backspace + tone key must not reach back
    // into the last Vietnamese word typed before switching.
    vKeyHookState* p = (vKeyHookState*)vKeyInit();
    vSetCheckSpelling();
    Uint16 viet[] = {KEY_V, KEY_I, KEY_E, KEY_T, KEY_SPACE};
    for (Uint16 k : viet) vKeyHandleEvent(vKeyEvent::Keyboard, vKeyEventState::KeyDown, k, 0, false);
    vKeyHandleEvent(vKeyEvent::Mouse, vKeyEventState::MouseDown, 0);   // what switchLanguage now does
    vKeyHandleEvent(vKeyEvent::Keyboard, vKeyEventState::KeyDown, KEY_DELETE, 0, false);
    vKeyHandleEvent(vKeyEvent::Keyboard, vKeyEventState::KeyDown, KEY_S, 0, false);
    assert(p->backspaceCount == 0);

    // Layout translation: a symbol must never reach the engine as the key under it on QWERTY.
    const Uint32 S = CAPS_MASK;
    struct { Uint16 ch; bool shift; Uint16 key; Uint32 want; } common[] = {
        {',', false, KEY_W, KEY_COMMA}, {'<', true, KEY_W, KEY_COMMA | S},           // Dvorak
        {'.', false, KEY_E, KEY_DOT}, {'\'', false, KEY_Q, KEY_QUOTE},
        {';', false, KEY_Z, KEY_SEMICOLON}, {'/', false, KEY_LEFT_BRACKET, KEY_SLASH},
        {'=', false, KEY_RIGHT_BRACKET, KEY_EQUALS},
        {'w', false, KEY_COMMA, KEY_W}, {'w', true, KEY_COMMA, KEY_W | S},
        {'#', false, KEY_BACK_SLASH, KEY_3 | S}, {0xA3, true, KEY_3, KEY_EMPTY},     // UK
        {'@', false, KEY_LEFT_BRACKET, KEY_2 | S},                                   // JIS
        {'$', false, KEY_RIGHT_BRACKET, KEY_4 | S}, {':', false, KEY_DOT, KEY_SEMICOLON | S}, // AZERTY
        {'.', true, KEY_COMMA, KEY_DOT}, {'m', false, KEY_SEMICOLON, KEY_M},
        {0, false, KEY_LEFT_BRACKET, KEY_EMPTY}, {0xFC, false, KEY_LEFT_BRACKET, KEY_EMPTY}, // dead ^, ü
        {'[', false, KEY_MINUS, KEY_LEFT_BRACKET}, {' ', true, KEY_SPACE, KEY_SPACE | S},
        {0xA0, false, KEY_SPACE, KEY_SPACE},
        {'<', false, 10, KEY_COMMA | S}, {0xA7, false, 10, KEY_EMPTY},               // ISO extra key
        {'.', false, 65, 65}, {'1', false, 83, KEY_1},                               // numpad
        {0x7F, false, KEY_DELETE, KEY_DELETE}, {'\r', false, KEY_RETURN, KEY_RETURN},
        {'\t', true, KEY_TAB, KEY_TAB | S}, {0xF702, false, KEY_LEFT, KEY_LEFT},
    };
    for (int type : {(int)vTelex, (int)vVNI, (int)vSimpleTelex1, (int)vSimpleTelex2}) {
        vInputType = type;
        for (auto& t : common) assert(layoutKeyCode(t.ch, t.shift, t.key) == t.want);
        // AZERTY digit row: VNI keeps tones unshifted / literal shifted; Telex goes by character.
        bool vni = type == vVNI;
        assert(layoutKeyCode('\'', false, KEY_4) == (vni ? KEY_4 : KEY_QUOTE));
        assert(layoutKeyCode(0xE9, false, KEY_2) == (vni ? KEY_2 : KEY_EMPTY));
        assert(layoutKeyCode('4', true, KEY_4) == (vni ? KEY_4 | S : KEY_4));
    }

    // What the app sends, end to end through the engine.
    auto type = [&](Uint16 ch, bool shift, Uint16 key) {
        Uint32 k = layoutKeyCode(ch, shift, key);
        vKeyHandleEvent(vKeyEvent::Keyboard, vKeyEventState::KeyDown, k & CHAR_MASK, k & S ? 1 : 0, (k & CHAR_MASK) == KEY_EMPTY);
    };
    auto reset = [] { vKeyHandleEvent(vKeyEvent::Mouse, vKeyEventState::MouseDown, 0); };
    vInputType = vSimpleTelex1;
    reset(); type('a', false, KEY_A); type(',', false, KEY_W); assert(p->code == vDoNothing);     // Dvorak a,
    reset(); type('a', false, KEY_A); type('w', false, KEY_COMMA); assert(p->code == vWillProcess); // Dvorak aw
    vInputType = vTelex;
    reset(); type('a', false, KEY_A);
    assert(p->code == vDoNothing);
    type('a', false, KEY_A);
    assert(p->code == vWillProcess && p->backspaceCount == 1 && p->newCharCount == 1);
    assert((p->charData[0] & CHAR_CODE_MASK) && (Uint16)p->charData[0] == u'â');
    reset(); type('t', false, KEY_T); type('$', false, KEY_RIGHT_BRACKET); assert(p->code == vDoNothing); // not ư
    reset(); type('t', false, KEY_T); type(0xFC, false, KEY_LEFT_BRACKET); assert(p->code == vDoNothing); // not ơ
    reset(); type('l', false, KEY_L); type('\'', false, KEY_4); type('a', false, KEY_Q); type('s', false, KEY_S);
    assert(p->code == vWillProcess);                                                              // AZERTY l'as -> l'á
    initMacroMap(nullptr, 0);
    addMacro("ko", "không");
    reset(); type('k', false, KEY_K); type('o', false, KEY_O); type('\'', false, KEY_4);
    assert(p->code == vReplaceMaro);                                                              // AZERTY ko'
    vInputType = vVNI;
    reset(); type('a', false, KEY_A); type('&', false, KEY_1); assert(p->code == vWillProcess);   // AZERTY VNI á
    reset(); type('a', false, KEY_A); type('1', true, KEY_1); assert(p->code == vDoNothing);      // literal 1

    puts("EngineCheck OK");
}
