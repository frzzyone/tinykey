//
//  MacroBridge.h
//  Tinykey
//
//  The engine's macro table (C++) for the SwiftUI panel. Every change is saved to "macroData".
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
#ifdef __cplusplus
extern "C" {
#endif

/// [[name, content], …]
NSArray<NSArray<NSString*>*>* MacroList(void);
/// Adds the macro, or replaces the content of an existing one with the same name.
/// NO if the name is longer than 255 bytes (UTF-8) or the content longer than 65535 bytes.
BOOL MacroSet(NSString* name, NSString* content);
void MacroDelete(NSString* name);
/// UniKey/OpenKey text format ("name:content" per line). append = keep existing macros.
void MacroImport(NSString* path, BOOL append);
void MacroExport(NSString* path);

#ifdef __cplusplus
}
#endif
NS_ASSUME_NONNULL_END
