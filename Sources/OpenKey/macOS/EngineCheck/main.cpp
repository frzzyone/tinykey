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

    puts("EngineCheck OK");
}
