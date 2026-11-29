//
//  AppDelegate.m
//  ModernKey
//
//  Created by Tuyen on 1/18/19.
//  Copyright © 2019 Tuyen Mai. All rights reserved.
//

#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>
#import <ServiceManagement/ServiceManagement.h>
#include <libproc.h>
#include <sys/proc_info.h>
#import "AppDelegate.h"
#import "OpenKeyManager.h"
#import "MJAccessibilityUtils.h"
#import "OpenKey-Swift.h"

AppDelegate* appDelegate;
extern void OnInputMethodChanged(void);
extern void RequestNewSession(void);
extern void OnActiveAppChanged(void);
extern void OnSpellCheckingChanged(void);
extern void switchLanguage(void);

//see document in Engine.h
int vLanguage = 1;
int vInputType = 0;
int vCodeTable = 0; // engine character-table index: always 0, Unicode
int vCheckSpelling = 1;
int vUseModernOrthography = 1;
int vQuickTelex = 0;
#define DEFAULT_SWITCH_STATUS 0x7A000206 //default option + z
int vSwitchKeyStatus = DEFAULT_SWITCH_STATUS;
int vRestoreIfWrongSpelling = 0;
int vSendKeyStepByStep = 0;
int vUseSmartSwitchKey = 1;
int vUpperCaseFirstChar = 0;
int vTempOffSpelling = 0;
int vQuickStartConsonant = 0;
int vQuickEndConsonant = 0;
int vOtherLanguage = 1; //new on version 2.0
int vTempOffOpenKey = 0; //new on version 2.0



//beta feature

// set while the control panel records a new switch key; the event tap passes keys through
int vRecordingHotKey = 0;

// Preference key -> engine global, used by applySetting:value:
static const struct { const char* key; int* var; } kSettingVars[] = {
    {"Spelling", &vCheckSpelling}, {"ModernOrthography", &vUseModernOrthography},
    {"QuickTelex", &vQuickTelex}, {"RestoreIfInvalidWord", &vRestoreIfWrongSpelling},
    {"UseSmartSwitchKey", &vUseSmartSwitchKey}, {"UpperCaseFirstChar", &vUpperCaseFirstChar},
    {"vTempOffSpelling", &vTempOffSpelling}, {"vQuickStartConsonant", &vQuickStartConsonant},
    {"vQuickEndConsonant", &vQuickEndConsonant}, {"vOtherLanguage", &vOtherLanguage},
    {"vTempOffOpenKey", &vTempOffOpenKey}, {"SwitchKeyStatus", &vSwitchKeyStatus},
};


@interface AppDelegate ()

@end


@implementation AppDelegate {
    BOOL _firstLaunch;
    
    NSStatusItem *statusItem;
    NSMenu *theMenu;
    
    
    NSMenuItem* mnuTelex;
    NSMenuItem* mnuVNI;
    NSMenuItem* mnuSimpleTelex1;
    NSMenuItem* mnuSimpleTelex2;
    
}

// First launch only: bring over settings, macros and per-app memory from the original OpenKey.
-(void)importLegacySettings {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:@"NonFirstTime"])
        return;
    NSDictionary* legacy = [defaults persistentDomainForName:LEGACY_OPENKEY_BUNDLE];
    for (NSString* key in legacy)
        [defaults setObject:legacy[key] forKey:key];
    [defaults removeObjectForKey:@"SendKeyStepByStep"]; // no longer in the panel, so don't carry a hidden "on"
    if (legacy.count && [defaults integerForKey:@"RunOnStartup"])
        [self setRunOnStartup:YES];
}

// Two input methods rewriting the same keystrokes garble Vietnamese text.
-(void)offerToQuitLegacyOpenKey {
    NSArray<NSRunningApplication*>* legacy = [NSRunningApplication runningApplicationsWithBundleIdentifier:LEGACY_OPENKEY_BUNDLE];
    if (legacy.count == 0)
        return;
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:@"OpenKey (bản gốc) đang chạy"];
    [alert setInformativeText:@"Chạy cùng lúc hai bộ gõ sẽ gây lỗi khi gõ tiếng Việt. Bạn nên thoát OpenKey bản gốc và gỡ nó khỏi Login Items."];
    [alert addButtonWithTitle:@"Thoát OpenKey gốc"];
    [alert addButtonWithTitle:@"Để sau"];
    [alert.window setLevel:NSStatusWindowLevel];
    if ([alert runModal] == NSAlertFirstButtonReturn) {
        for (NSRunningApplication* app in legacy)
            [app terminate];
    }
}

// Ask once, then start by itself as soon as access is granted (no relaunch needed).
-(void)waitForPermission {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Tinykey cần quyền Accessibility để gõ tiếng Việt";
    alert.informativeText = @"Bấm “Mở cài đặt” rồi bật Tinykey trong danh sách. Tinykey sẽ tự chạy khi được cấp quyền.";
    [alert addButtonWithTitle:@"Mở cài đặt"];
    [alert addButtonWithTitle:@"Thoát"];
    [alert.window setLevel:NSStatusWindowLevel];
    if ([alert runModal] != NSAlertFirstButtonReturn) {
        [NSApp terminate:nil];
        return;
    }
    MJAccessibilityOpenPanel();
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer* timer) {
        if (MJAccessibilityIsEnabled()) {
            [timer invalidate];
            [self start];
        }
    }];
}

// Run from Downloads, macOS launches a read-only copy at a random path (App Translocation).
-(BOOL)isTranslocated {
    return [NSBundle.mainBundle.bundlePath containsString:@"/AppTranslocation/"];
}

- (void)applicationWillFinishLaunching:(NSNotification *)notification {
    // Not shown (menu-bar app), but provides ⌘W and the Edit shortcuts in text fields.
    // No ⌘Q: quitting the input method by accident from its settings window is worse than useful.
    NSMenu* mainMenu = [[NSMenu alloc] init];
    NSMenu* appMenu = [[NSMenu alloc] init];
    [appMenu addItemWithTitle:@"Đóng cửa sổ" action:@selector(performClose:) keyEquivalent:@"w"];
    [mainMenu addItemWithTitle:@"" action:nil keyEquivalent:@""].submenu = appMenu;
    NSMenu* editMenu = [[NSMenu alloc] initWithTitle:@"Edit"];
    [editMenu addItemWithTitle:@"Undo" action:NSSelectorFromString(@"undo:") keyEquivalent:@"z"];
    [editMenu addItemWithTitle:@"Redo" action:NSSelectorFromString(@"redo:") keyEquivalent:@"Z"];
    [editMenu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [editMenu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [editMenu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [editMenu addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    [mainMenu addItemWithTitle:@"" action:nil keyEquivalent:@""].submenu = editMenu;
    NSApp.mainMenu = mainMenu;
}

- (void)applicationDidFinishLaunching:(NSNotification *)aNotification {
    appDelegate = self;
    _firstLaunch = ![[NSUserDefaults standardUserDefaults] boolForKey:@"NonFirstTime"]; // before importing OpenKey's
    [self importLegacySettings];
    
    [self registerSupportedNotification];
    
    // OpenKey stored a 50 ms tooltip delay in its preferences (imported on first launch); use the system's
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"NSInitialToolTipDelay"];
    
    //check whether this app has been launched before that or not
    //Only check instances owned by current user (for multi-user/Fast User Switching support)
    uid_t currentUID = getuid();
    NSArray<NSRunningApplication *>* runningApps = [[NSWorkspace sharedWorkspace] runningApplications];
    pid_t myPID = [[NSProcessInfo processInfo] processIdentifier];
    BOOL alreadyRunning = NO;

    for (NSRunningApplication *app in runningApps) {
        if ([app.bundleIdentifier isEqualToString:OPENKEY_BUNDLE] &&
            app.processIdentifier != myPID) {
            pid_t pid = app.processIdentifier;
            struct proc_bsdinfo proc;
            int size = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &proc, sizeof(proc));
            if (size == sizeof(proc) && proc.pbi_uid == currentUID) {
                alreadyRunning = YES;
                break;
            }
        }
    }

    if (alreadyRunning) {
        [NSApp terminate:nil];
        return;
    }
    
    [self offerToQuitLegacyOpenKey];

    if ([self isTranslocated]) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Hãy chép Tinykey vào thư mục Applications";
        alert.informativeText = @"Tinykey đang chạy từ một bản tạm của macOS (ví dụ khi mở ngay trong Downloads), nên không thể tự khởi động cùng macOS. Kéo Tinykey.app vào Applications rồi mở lại.";
        [alert.window setLevel:NSStatusWindowLevel];
        [alert runModal];
    }

    if (!MJAccessibilityIsEnabled()) {
        [self waitForPermission];
        return;
    }
    [self start];
}

-(void)start {
    [self createStatusBarMenu];
    
    //init
    dispatch_async(dispatch_get_main_queue(), ^{
        // first launch: the panel is how people find the settings (a click on the icon toggles the language)
        if (![OpenKeyManager initEventTap] || self->_firstLaunch)
            [self onControlPanelSelected];
    });
    
    //load default config if is first launch
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"NonFirstTime"] == 0) {
        [self loadDefaultConfig];
    }
    [[NSUserDefaults standardUserDefaults] setInteger:1 forKey:@"NonFirstTime"];
    
    // silent unless a newer release exists
    [OpenKeyManager checkNewVersion:nil callbackFunc:nil];
    
    // Show the real login-item state; only the user (or reset) changes it.
    [[NSUserDefaults standardUserDefaults] setInteger:(SMAppService.mainAppService.status == SMAppServiceStatusEnabled) forKey:@"RunOnStartup"];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [self onControlPanelSelected];
    return YES;
}

- (void)applicationWillTerminate:(NSNotification *)aNotification {
    // Insert code here to tear down your application
}

-(void) createStatusBarMenu {
    NSStatusBar *statusBar = [NSStatusBar systemStatusBar];
    statusItem = [statusBar statusItemWithLength:NSVariableStatusItemLength];
    
    theMenu = [[NSMenu alloc] initWithTitle:@""];
    [theMenu setAutoenablesItems:NO];
    
    // input types listed inline under a heading
    [theMenu addItemWithTitle:@"Kiểu gõ" action:nil keyEquivalent:@""].enabled = NO;
    mnuTelex = [theMenu addItemWithTitle:@"Telex" action:@selector(onInputTypeSelected:) keyEquivalent:@""];
    mnuTelex.tag = 0;
    mnuVNI = [theMenu addItemWithTitle:@"VNI" action:@selector(onInputTypeSelected:) keyEquivalent:@""];
    mnuVNI.tag = 1;
    mnuSimpleTelex1 = [theMenu addItemWithTitle:@"Simple Telex 1" action:@selector(onInputTypeSelected:) keyEquivalent:@""];
    mnuSimpleTelex1.tag = 2;
    mnuSimpleTelex2 = [theMenu addItemWithTitle:@"Simple Telex 2" action:@selector(onInputTypeSelected:) keyEquivalent:@""];
    mnuSimpleTelex2.tag = 3;
    
    [theMenu addItem:[NSMenuItem separatorItem]];
    
    [theMenu addItemWithTitle:@"Bảng điều khiển..." action:@selector(onControlPanelSelected) keyEquivalent:@""];
    [theMenu addItemWithTitle:@"Gõ tắt..." action:@selector(onMacroSelected) keyEquivalent:@""];
    [theMenu addItemWithTitle:@"Giới thiệu" action:@selector(onAboutSelected) keyEquivalent:@""];
    [theMenu addItem:[NSMenuItem separatorItem]];
    
    // own action, not terminate:, so macOS doesn't add its automatic Quit icon
    [theMenu addItemWithTitle:@"Thoát" action:@selector(onQuit) keyEquivalent:@""];
    
    
    
    // Click toggles Tiếng Việt / English; right-click (or ⌃-click) opens the menu.
    statusItem.button.target = self;
    statusItem.button.action = @selector(onStatusItemClicked:);
    [statusItem.button sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
    // VoiceOver can't right-click: expose the menu as an accessibility action
    __weak AppDelegate* weakSelf = self;
    statusItem.button.accessibilityCustomActions = @[[[NSAccessibilityCustomAction alloc] initWithName:@"Mở menu" handler:^BOOL{
        [weakSelf showStatusMenu];
        return YES;
    }]];
    
    [self fillData];
}

-(void)onStatusItemClicked:(id)sender {
    NSEvent* event = NSApp.currentEvent;
    if (event.type == NSEventTypeRightMouseUp || (event.modifierFlags & NSEventModifierFlagControl)) {
        [self showStatusMenu];
    } else {
        switchLanguage(); // same path as the switch hotkey
    }
}

-(void)onQuit {
    [NSApp terminate:nil];
}

-(void)showStatusMenu {
    // attach the menu only while it's shown, so a plain click stays a toggle
    statusItem.menu = theMenu;
    [statusItem.button performClick:nil];
    statusItem.menu = nil;
}

-(void)loadDefaultConfig {
    vLanguage = 1; [[NSUserDefaults standardUserDefaults] setInteger:vLanguage forKey:@"InputMethod"];
    vInputType = 0; [[NSUserDefaults standardUserDefaults] setInteger:vInputType forKey:@"InputType"];
    vCheckSpelling = 1; [[NSUserDefaults standardUserDefaults] setInteger:vCheckSpelling forKey:@"Spelling"];
    vSwitchKeyStatus = DEFAULT_SWITCH_STATUS; [[NSUserDefaults standardUserDefaults] setInteger:vSwitchKeyStatus forKey:@"SwitchKeyStatus"];
    vQuickTelex = 0; [[NSUserDefaults standardUserDefaults] setInteger:vQuickTelex forKey:@"QuickTelex"];
    vUseModernOrthography = 0; [[NSUserDefaults standardUserDefaults] setInteger:vUseModernOrthography forKey:@"ModernOrthography"];
    vRestoreIfWrongSpelling = 0; [[NSUserDefaults standardUserDefaults] setInteger:vRestoreIfWrongSpelling forKey:@"RestoreIfInvalidWord"];
    vSendKeyStepByStep = 0;[[NSUserDefaults standardUserDefaults] setInteger:vSendKeyStepByStep forKey:@"SendKeyStepByStep"];
    vUseSmartSwitchKey = 1;[[NSUserDefaults standardUserDefaults] setInteger:vUseSmartSwitchKey forKey:@"UseSmartSwitchKey"];
    vUpperCaseFirstChar = 0;[[NSUserDefaults standardUserDefaults] setInteger:vUpperCaseFirstChar forKey:@"UpperCaseFirstChar"];
    vTempOffSpelling = 0;[[NSUserDefaults standardUserDefaults] setInteger:vTempOffSpelling forKey:@"vTempOffSpelling"];
    vQuickStartConsonant = 0;[[NSUserDefaults standardUserDefaults] setInteger:vQuickStartConsonant forKey:@"vQuickStartConsonant"];
    vQuickEndConsonant = 0;[[NSUserDefaults standardUserDefaults] setInteger:vQuickEndConsonant forKey:@"vQuickEndConsonant"];
    vOtherLanguage = 1;[[NSUserDefaults standardUserDefaults] setInteger:vOtherLanguage forKey:@"vOtherLanguage"];
    vTempOffOpenKey = 0;[[NSUserDefaults standardUserDefaults] setInteger:vTempOffOpenKey forKey:@"vTempOffOpenKey"];

    [[NSUserDefaults standardUserDefaults] setInteger:1 forKey:@"RunOnStartup"];
    [self setRunOnStartup:YES];

    // apply the side effects the individual settings would have triggered
    OnSpellCheckingChanged();

    [self fillData];
}

-(int)switchKeyStatus {
    return vSwitchKeyStatus;
}

-(void)setRecordingHotKey:(BOOL)recording {
    vRecordingHotKey = recording;
}

-(void)applySetting:(NSString*)key value:(NSInteger)value {
    [[NSUserDefaults standardUserDefaults] setInteger:value forKey:key];
    for (size_t i = 0; i < sizeof(kSettingVars) / sizeof(kSettingVars[0]); i++) {
        if (strcmp(kSettingVars[i].key, key.UTF8String) == 0)
            *kSettingVars[i].var = (int)value;
    }
    if ([key isEqualToString:@"Spelling"]) {
        OnSpellCheckingChanged();
    } else if ([key isEqualToString:@"RunOnStartup"]) {
        [self setRunOnStartup:value];
    }
}

-(void)setRunOnStartup:(BOOL)val {
    NSError *error = nil;
    SMAppService *service = [SMAppService mainAppService];
    if (val && [self isTranslocated])
        val = NO; // the temporary path won't exist at next login
    BOOL enabled = service.status == SMAppServiceStatusEnabled;
    if (val != enabled && !(val ? [service registerAndReturnError:&error] : [service unregisterAndReturnError:&error]))
        NSLog(@"Tinykey: login item %@ failed: %@", val ? @"register" : @"unregister", error);
    // keep the toggle truthful if registration failed or needs approval
    [[NSUserDefaults standardUserDefaults] setInteger:(service.status == SMAppServiceStatusEnabled) forKey:@"RunOnStartup"];
}

#pragma mark -StatusBar menu data

- (void) fillData {
    //fill data
    NSInteger intInputMethod = [[NSUserDefaults standardUserDefaults] integerForKey:@"InputMethod"];
    NSImage* icon = [NSImage imageNamed:intInputMethod == 1 ? @"Status" : @"StatusEng"];
    icon.template = YES; // monochrome, adapts to light/dark menu bars
    statusItem.button.image = icon;
    statusItem.button.accessibilityLabel = intInputMethod == 1 ? @"Tinykey: Tiếng Việt" : @"Tinykey: English";
    vLanguage = (int)intInputMethod;
    
    NSInteger intInputType = [[NSUserDefaults standardUserDefaults] integerForKey:@"InputType"];
    [mnuTelex setState:NSControlStateValueOff];
    [mnuVNI setState:NSControlStateValueOff];
    [mnuSimpleTelex1 setState:NSControlStateValueOff];
    [mnuSimpleTelex2 setState:NSControlStateValueOff];
    if (intInputType == 0) {
        [mnuTelex setState:NSControlStateValueOn];
    } else if (intInputType == 1) {
        [mnuVNI setState:NSControlStateValueOn];
    } else if (intInputType == 2) {
        [mnuSimpleTelex1 setState:NSControlStateValueOn];
    } else if (intInputType == 3) {
        [mnuSimpleTelex2 setState:NSControlStateValueOn];
    }
    vInputType = (int)intInputType;
    
    NSInteger intSwitchKeyStatus = [[NSUserDefaults standardUserDefaults] integerForKey:@"SwitchKeyStatus"];
    vSwitchKeyStatus = (int)intSwitchKeyStatus;
    if (vSwitchKeyStatus == 0)
        vSwitchKeyStatus = DEFAULT_SWITCH_STATUS;
    
}

-(void)onImputMethodChanged:(BOOL)willNotify {
    NSInteger intInputMethod = [[NSUserDefaults standardUserDefaults] integerForKey:@"InputMethod"];
    if (intInputMethod == 0)
        intInputMethod = 1;
    else
        intInputMethod = 0;
    vLanguage = (int)intInputMethod;
    [[NSUserDefaults standardUserDefaults] setInteger:intInputMethod forKey:@"InputMethod"];

    [self fillData];
    
    if (willNotify)
        OnInputMethodChanged();
}

#pragma mark -StatusBar menu action
- (void)onInputMethodSelected {
    [self onImputMethodChanged:YES];
}

- (void)onInputTypeSelected:(id)sender {
    NSMenuItem *menuItem = (NSMenuItem*) sender;
    [self onInputTypeSelectedIndex:(int)menuItem.tag];
}

- (void)onInputTypeSelectedIndex:(int)index {
    [[NSUserDefaults standardUserDefaults] setInteger:index forKey:@"InputType"];
    vInputType = index;
    [self fillData];
}

-(void) onControlPanelSelected {
    [OpenKeyManager initEventTap]; // retry in case Accessibility was granted after launch
    [ControlPanel show];
}

-(void) onMacroSelected {
    [ControlPanel showWithTab:1];
}

-(void) onAboutSelected {
    [ControlPanel showWithTab:3];
}

#pragma mark -Short key event
-(void)onSwitchLanguage {
    [self onInputMethodSelected];
}

#pragma mark Reset OpenKey after mac computer awake
-(void)receiveWakeNote: (NSNotification*)note {
    [OpenKeyManager initEventTap];
}

-(void)receiveSleepNote: (NSNotification*)note {
    [OpenKeyManager stopEventTap];
}

-(void)receiveActiveSpaceChanged: (NSNotification*)note {
    RequestNewSession();
}

-(void)activeAppChanged: (NSNotification*)note {
    if (vUseSmartSwitchKey && [OpenKeyManager isInited]) {
        OnActiveAppChanged();
    }
}

-(void)registerSupportedNotification {
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver: self
                                                           selector: @selector(receiveWakeNote:)
                                                               name: NSWorkspaceDidWakeNotification object: NULL];
    
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver: self
                                                           selector: @selector(receiveSleepNote:)
                                                               name: NSWorkspaceWillSleepNotification object: NULL];
    
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver: self
                                                           selector: @selector(receiveActiveSpaceChanged:)
                                                               name: NSWorkspaceActiveSpaceDidChangeNotification object: NULL];
    
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver: self
                                                           selector: @selector(activeAppChanged:)
                                                               name: NSWorkspaceDidActivateApplicationNotification object: NULL];
}
@end
