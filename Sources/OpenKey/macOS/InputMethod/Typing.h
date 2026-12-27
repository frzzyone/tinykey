#import <Cocoa/Cocoa.h>

// There is one engine, so one typing state, owned by the controller whose field is being typed in.
// macOS makes a controller per field and doesn't promise to end the old one before starting the new.
void typingInit();
void typingBegin(id owner, id client);
BOOL typingKey(id owner, NSEvent* event, id client); // NO = the app types the key itself
void typingEnd(id owner);                            // does nothing if another field has taken over
void typingSetStyle(int inputType);                  // vTelex, vVNI, vSimpleTelex1, vSimpleTelex2

// Defined by the app (and by the check). App ids and outcomes only, never typed text.
void typingLog(id client, NSString* what);
