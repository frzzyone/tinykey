#import <Cocoa/Cocoa.h>

void typingInit();
BOOL handleKey(NSEvent* event, id client);
void commitMarked(id client);
void resetTyping();

// Defined by the app (and by the check). App ids and outcomes only, never typed text.
void typingLog(id client, NSString* what);
