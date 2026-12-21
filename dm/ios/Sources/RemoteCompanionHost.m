// SPDX-License-Identifier: GPL-3.0-or-later
// iPad owns the guest. The phone receives the same paired, guarded transport
// used by Mac; UIKit lifecycle and local panel ownership remain on the iPad.
#import <UIKit/UIKit.h>
#import "RemoteCompanionHost.h"
#import "../../host/remote_companion.h"
#import "../../host/companion_apple.h"

@interface DMRemoteCompanionHost ()
@property DMRemoteCompanionServer *server;
@property(nonatomic) BOOL requested,clientMode,background;
@property(copy) NSString *lastStatus,*code;
@property uint16_t currentPort;
@property double codeDeadline;
@property BOOL serving;
@end
@implementation DMRemoteCompanionHost
+ (instancetype)shared{static DMRemoteCompanionHost *host;static dispatch_once_t once;dispatch_once(&once,^{host=[self new];});return host;}
- (instancetype)init{return [self initWithDirectory:nil];}
- (instancetype)initWithDirectory:(NSURL *)directory{
    if((self=[super init])){
        _lastStatus=@"Phone companion is off.";_code=@"";_background=UIApplication.sharedApplication.applicationState==UIApplicationStateBackground;
        _requested=[NSUserDefaults.standardUserDefaults boolForKey:@"DmPhoneCompanionHostEnabled"];
        if(self.supported){
            NSURL *support=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
            if(!directory)directory=[support URLByAppendingPathComponent:@"AnimalDuo/PhoneCompanion" isDirectory:YES];DMCompanion *engine=DMCompanion.shared;
            __weak DMRemoteCompanionHost *weak=self;
            _server=[[DMRemoteCompanionServer alloc]initWithDirectory:directory reader:^NSDictionary *{return engine.snapshot;} action:^(NSString *name,int64_t arg,NSDictionary *expected,void (^done)(BOOL,NSDictionary *)){[engine performAction:name argument:arg expected:expected completion:done];} image:^(NSString *key,void (^done)(NSData *,NSUInteger,NSUInteger)){[engine image:key completion:done];} visibility:^(BOOL visible){DMRemoteCompanionHost *s=weak;if(!s)return;@synchronized(s){if(visible && !s->_serving)return;[engine setRemoteControlled:visible];if(visible)[engine start];}}];
            _server.deviceKind=@"iPad";_server.advertisedName=[NSString stringWithFormat:@"AnimalDuo %@",UIDevice.currentDevice.name];
            _server.statusChanged=^(NSString *status,uint16_t port){DMRemoteCompanionHost *s=weak;if(!s)return;s.lastStatus=status;s.currentPort=port;[s notify];};
            NSNotificationCenter *nc=NSNotificationCenter.defaultCenter;
            [nc addObserver:self selector:@selector(backgrounded:) name:UIApplicationDidEnterBackgroundNotification object:nil];
            [nc addObserver:self selector:@selector(foregrounded:) name:UIApplicationDidBecomeActiveNotification object:nil];
            [nc addObserver:self selector:@selector(ownerChanged:) name:@"DmCompanionOwnerChanged" object:engine];
            [self reconcile];
        }
    }return self;
}
- (BOOL)supported{return UIDevice.currentDevice.userInterfaceIdiom==UIUserInterfaceIdiomPad && DMCompanion.shared.supported;}
- (BOOL)enabled{return self.supported && self.requested;}
- (BOOL)connected{return DMCompanion.shared.remoteControlled;}
- (NSString *)status{if(self.background && self.enabled)return @"iPad is in the background. Reconnect when the game returns.";if(self.clientMode && self.enabled)return @"Sharing pauses while this iPad is a companion.";return self.lastStatus;}
- (uint16_t)port{return self.currentPort;}
- (NSString *)pairingCode{return self.pairingSeconds?self.code:@"";}
- (NSUInteger)pairingSeconds{return MAX(0,ceil(self.codeDeadline-NSProcessInfo.processInfo.systemUptime));}
- (void)notify{[NSNotificationCenter.defaultCenter postNotificationName:@"DmMobileCompanionHostChanged" object:self];}
- (void)reconcile{
    BOOL serve=self.enabled && !self.background && !self.clientMode;
    // Revoke the guest capability before UIKit can suspend dispatch queues.
    // A late authentication callback cannot acquire it again while paused.
    @synchronized(self){_serving=serve;if(!serve)[DMCompanion.shared setRemoteControlled:NO];}
    if(serve)[self.server start];
    else{[self.server stop];self.code=@"";self.codeDeadline=0;}
    [self notify];
}
- (void)setEnabled:(BOOL)enabled{self.requested=enabled && self.supported;[NSUserDefaults.standardUserDefaults setBool:self.requested forKey:@"DmPhoneCompanionHostEnabled"];[self reconcile];}
- (void)setClientMode:(BOOL)client{_clientMode=client;[self reconcile];}
- (void)pair{
    if(!self.supported || self.background || self.clientMode)return;
    [self setEnabled:YES];self.code=[self.server openPairing];self.codeDeadline=NSProcessInfo.processInfo.systemUptime+120;[self notify];
}
- (void)backgrounded:(NSNotification *)note{(void)note;self.background=YES;[self reconcile];}
- (void)foregrounded:(NSNotification *)note{(void)note;self.background=NO;[self reconcile];}
- (void)ownerChanged:(NSNotification *)note{(void)note;if(self.connected){self.code=@"";self.codeDeadline=0;}[self notify];}
@end
