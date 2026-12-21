// SPDX-License-Identifier: GPL-3.0-or-later
#import <TargetConditionals.h>
#if TARGET_OS_OSX
#import <Cocoa/Cocoa.h>
#include <sys/stat.h>
#import "remote_companion.h"
#import "companion_apple.h"

static NSString *remoteText(NSString *key){NSString *lang=getenv("DM_LANG")?@(getenv("DM_LANG")):@"zh-Hans";NSString *path=[NSBundle.mainBundle pathForResource:lang ofType:@"lproj"];NSBundle *b=path?[NSBundle bundleWithPath:path]:NSBundle.mainBundle;return [b localizedStringForKey:key value:key table:@"RemoteCompanion"];}
@interface DMRemoteMenu:NSObject
@property DMRemoteCompanionServer *server;
@property NSMenuItem *toggle;
@property NSPanel *panel;
@property NSTextField *statusLabel,*codeLabel;
@property BOOL enabled;
@end
@implementation DMRemoteMenu
- (instancetype)init{
    if((self=[super init])){
        NSURL *support=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL *dir=[[support URLByAppendingPathComponent:@"AnimalDuo" isDirectory:YES]URLByAppendingPathComponent:@"PhoneCompanion" isDirectory:YES];
        if(getenv("DM_REMOTE_DIRECTORY"))dir=[NSURL fileURLWithPath:@(getenv("DM_REMOTE_DIRECTORY")) isDirectory:YES];
        DMCompanion *engine=DMCompanion.shared;
        _server=[[DMRemoteCompanionServer alloc]initWithDirectory:dir reader:^NSDictionary *{return engine.snapshot;} action:^(NSString *name,int64_t arg,NSDictionary *expected,void (^done)(BOOL,NSDictionary *)){[engine performAction:name argument:arg expected:expected completion:done];} image:^(NSString *key,void (^done)(NSData *,NSUInteger,NSUInteger)){[engine image:key completion:done];} visibility:^(BOOL visible){[engine setRemoteControlled:visible];if(visible)[engine start];}];
        __weak DMRemoteMenu *weak=self;_server.statusChanged=^(NSString *status,uint16_t port){DMRemoteMenu *s=weak;if(!s)return;fprintf(stderr,"remote companion: %s (port %u)\n",status.UTF8String,port);s.statusLabel.stringValue=[NSString stringWithFormat:@"%@%@",remoteText(status),port?[NSString stringWithFormat:@"\n%@:%u",NSHost.currentHost.localizedName?:@"Mac",port]:@""];};
    }return self;
}
- (void)setOn:(BOOL)on{self.enabled=on;self.toggle.state=on?NSControlStateValueOn:NSControlStateValueOff;if(on)[self.server start];else{[self.server stop];self.codeLabel.stringValue=@"";}}
- (void)toggleService:(id)sender{(void)sender;[self setOn:!self.enabled];if(self.enabled)[self pair:nil];}
- (void)pair:(id)sender{
    (void)sender;if(!self.enabled)[self setOn:YES];
    if(!self.panel){
        self.panel=[[NSPanel alloc]initWithContentRect:NSMakeRect(0,0,440,270) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];self.panel.title=remoteText(@"Phone companion");self.panel.releasedWhenClosed=NO;
        NSTextField *help=[NSTextField wrappingLabelWithString:remoteText(@"Open Companion mode in the phone settings on the same Wi-Fi, select this Mac and enter the code. Map, Critterpedia and pockets come from the running Mac game.")];help.frame=NSMakeRect(24,150,392,90);[self.panel.contentView addSubview:help];
        self.codeLabel=[NSTextField labelWithString:@""];self.codeLabel.font=[NSFont monospacedDigitSystemFontOfSize:36 weight:NSFontWeightSemibold];self.codeLabel.alignment=NSTextAlignmentCenter;self.codeLabel.frame=NSMakeRect(24,103,392,48);[self.panel.contentView addSubview:self.codeLabel];
        self.statusLabel=[NSTextField wrappingLabelWithString:remoteText(@"Code expires in two minutes. Pair again to replace the connected phone.")];self.statusLabel.frame=NSMakeRect(24,48,392,50);[self.panel.contentView addSubview:self.statusLabel];
        NSButton *refresh=[NSButton buttonWithTitle:remoteText(@"New pairing code") target:self action:@selector(pair:)];refresh.frame=NSMakeRect(120,12,200,30);[self.panel.contentView addSubview:refresh];[self.panel center];
    }
    self.codeLabel.stringValue=[self.server openPairing];self.statusLabel.stringValue=remoteText(@"Code expires in two minutes. Pair again to replace the connected phone.");[self.panel orderFront:nil];
}
@end
void dm_remote_companion_mac_menu(void){
    static DMRemoteMenu *owner;owner=[DMRemoteMenu new];NSMenu *menu=[[NSMenu alloc]initWithTitle:remoteText(@"Phone companion")];
    owner.toggle=[menu addItemWithTitle:remoteText(@"Enable phone companion") action:@selector(toggleService:) keyEquivalent:@""];owner.toggle.target=owner;
    [menu addItemWithTitle:remoteText(@"Pair phone…") action:@selector(pair:) keyEquivalent:@""].target=owner;
    [[NSApp.mainMenu addItemWithTitle:remoteText(@"Phone companion") action:nil keyEquivalent:@""]setSubmenu:menu];
    // Local validation can enable the same production service without a dialog.
    if(getenv("DM_REMOTE_ENABLE") && atoi(getenv("DM_REMOTE_ENABLE"))){[owner setOn:YES];if(getenv("DM_REMOTE_PAIR_FILE")){NSString *code=[owner.server openPairing];[code writeToFile:@(getenv("DM_REMOTE_PAIR_FILE")) atomically:YES encoding:NSUTF8StringEncoding error:nil];chmod(getenv("DM_REMOTE_PAIR_FILE"),0600);}}
}
#endif
