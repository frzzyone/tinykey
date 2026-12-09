//
//  OpenKeyManager.m
//  OpenKey
//
//  Created by Tuyen on 1/27/19.
//  Copyright © 2019 Tuyen Mai. All rights reserved.
//

#import "OpenKeyManager.h"

extern void OpenKeyInit(void);

extern CGEventRef OpenKeyCallback(CGEventTapProxy proxy,
                                  CGEventType type,
                                  CGEventRef event,
                                  void *refcon);


@interface OpenKeyManager ()

@end

@implementation OpenKeyManager {

}
static BOOL _isInited = NO;

CFMachPortRef             eventTap; // shared with OpenKeyCallback for re-enabling
static CGEventMask        eventMask;
static CFRunLoopSourceRef runLoopSource;

+(BOOL)isInited {
    return _isInited;
}

+(BOOL)initEventTap {
    if (_isInited)
        return true;
    
    //init modernKey once; initEventTap runs again after every wake
    static dispatch_once_t engineInit;
    dispatch_once(&engineInit, ^{ OpenKeyInit(); });
    
    // Create an event tap. We are interested in key presses.
    eventMask = ((1 << kCGEventKeyDown) |
                 (1 << kCGEventKeyUp) |
                 (1 << kCGEventFlagsChanged) |
                 (1 << NSEventTypeSystemDefined) | // media keys, to cancel modifier-only hotkeys
                 (1 << kCGEventLeftMouseDown) |
                 (1 << kCGEventRightMouseDown) |
                 (1 << kCGEventLeftMouseDragged) |
                 (1 << kCGEventRightMouseDragged));
    
    // Let upstream monitors see the original input before TinyKey replaces it.
    eventTap = CGEventTapCreate(kCGSessionEventTap,
                                kCGTailAppendEventTap,
                                0,
                                eventMask,
                                OpenKeyCallback,
                                NULL);
    
    if (!eventTap) {
        
        fprintf(stderr, "failed to create event tap\n");
        return NO;
    }
    
    _isInited = YES;
    
    // Create a run loop source.
    runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0);
    
    // Add to the current run loop.
    CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, kCFRunLoopCommonModes);
    
    // Enable the event tap.
    CGEventTapEnable(eventTap, true);
    
    return YES;
}

+(BOOL)stopEventTap {
    if (_isInited) { //release all object
        CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, kCFRunLoopCommonModes);
        CFRelease(runLoopSource);
        runLoopSource = nil;
        
        CFMachPortInvalidate(eventTap);
        CFRelease(eventTap);
        eventTap = nil;
        
        _isInited = false;
    }
    return YES;
}

+(NSString*)getBuildDate {
    return [NSString stringWithUTF8String:__DATE__];
}

#pragma mark -Alerts
+(void)showMessage:(NSWindow*)window message:(NSString*)msg subMsg:(NSString*)subMsg {
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:msg];
    [alert setInformativeText:subMsg];
    [alert addButtonWithTitle:@"OK"];
    if (window) {
        [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse returnCode) {
        }];
    } else {
        [alert runModal];
    }
}

#pragma mark -AutoUpdate feature

// Latest GitHub release vs. this build's CFBundleShortVersionString (tags look like "v2.1.0").
+(void)checkNewVersion:(NSWindow*)parent callbackFunc:(CheckNewVersionCallback) callback {
    NSURL* url = [NSURL URLWithString:@"https://api.github.com/repos/" PROJECT_REPO "/releases/latest"];
    [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSString* current = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        NSString* latest = nil;
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (status == 404) {
            latest = current; // no release published yet
        } else if (status == 200 && data) {
            id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([object isKindOfClass:[NSDictionary class]] && [object[@"tag_name"] isKindOfClass:[NSString class]])
                latest = [object[@"tag_name"] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"vV"]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            // callback != nil means the user pressed "check now": always report back
            if (callback != nil)
                callback();
            if (latest == nil) {
                if (callback != nil)
                    [self showMessage:parent message:@"Không kiểm tra được phiên bản mới!" subMsg:@"Vui lòng kiểm tra kết nối mạng rồi thử lại."];
                return;
            }
            BOOL newer = [latest compare:current options:NSNumericSearch] == NSOrderedDescending;
            if (callback == nil && [latest isEqualToString:[[NSUserDefaults standardUserDefaults] stringForKey:@"SkippedVersion"]])
                return; // the user chose to skip this version; "Kiểm tra ngay" still shows it
            if (newer || callback != nil)
                [self showUpdateMessage:parent needUpdating:newer newVersion:latest];
        });
    }] resume];
}

+(void)showUpdateMessage:(NSWindow*)parent needUpdating:(BOOL)needUpdating newVersion:(NSString*)versionString {
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:(needUpdating ? [NSString stringWithFormat:@"Tinykey có phiên bản mới (%@), bạn có muốn cập nhật không?", versionString] : @"Bạn đang dùng phiên bản mới nhất!")];
    [alert setInformativeText:(needUpdating ? @"Bấm 'Có' để mở trang tải về." : @"")];
    
    if (!needUpdating) {
        [alert addButtonWithTitle:@"OK"];
    } else {
        [alert addButtonWithTitle:@"Có"];
        [alert addButtonWithTitle:@"Không"];
    }
    if (parent == nil) {
        if (needUpdating)
            [alert addButtonWithTitle:@"Bỏ qua bản này"];
        [alert.window makeKeyAndOrderFront:nil];
        [alert.window setLevel:NSStatusWindowLevel];
        NSModalResponse res = [alert runModal];
        if (res == NSAlertFirstButtonReturn && needUpdating) {
            [self launchUpdateHelper];
        } else if (res == NSAlertThirdButtonReturn) {
            [[NSUserDefaults standardUserDefaults] setObject:versionString forKey:@"SkippedVersion"];
        }
    } else {
        [alert beginSheetModalForWindow:parent completionHandler:^(NSModalResponse returnCode) {
            if (returnCode == 1000 && needUpdating) {
                [self launchUpdateHelper];
            }
        }];
    }
}

+(void)launchUpdateHelper {
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://github.com/" PROJECT_REPO "/releases/latest"]];
}
@end
