// Production UIKit host controller and TLS listener, with an owned guest boundary.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "../Sources/RemoteCompanionHost.h"
#import "../../host/companion_apple.h"
#import "../../host/remote_companion.h"
#include <assert.h>
#include "remote_catalog_fixture.inc"
static NSMutableDictionary *inventoryState;
static UIUserInterfaceIdiom fixtureIdiom=UIUserInterfaceIdiomPad;
static UIUserInterfaceIdiom deviceIdiom(id device,SEL selector){(void)device;(void)selector;return fixtureIdiom;}
@interface DMCompanion ()
@property BOOL fixtureOwner;
@end
@implementation DMCompanion
+ (instancetype)shared{static DMCompanion *c;static dispatch_once_t once;dispatch_once(&once,^{c=[self new];});return c;}
- (BOOL)supported{return YES;}
- (NSDictionary *)snapshot{@synchronized(inventoryState){return [inventoryState copy];}}
- (BOOL)remoteControlled{return self.fixtureOwner;}
- (void)setRemoteControlled:(BOOL)value{self.fixtureOwner=value;dispatch_async(dispatch_get_main_queue(),^{[NSNotificationCenter.defaultCenter postNotificationName:@"DmCompanionOwnerChanged" object:self];});}
- (void)start{}
- (void)setVisible:(BOOL)value{(void)value;}
- (void)action:(NSString *)name argument:(int64_t)arg{(void)name;(void)arg;}
- (void)performAction:(NSString *)name argument:(int64_t)arg expected:(NSDictionary *)expected completion:(void (^)(BOOL,NSDictionary *))done{
    @synchronized(inventoryState){
        if(!self.remoteControlled){done(NO,[inventoryState copy]);return;}
        for(NSString *key in expected)if(![expected[key]isEqual:inventoryState[key]]){done(NO,[inventoryState copy]);return;}
        DMRemoteFixtureRead(inventoryState,name,arg);
        if([name isEqual:@"bag_sort"]){inventoryState[@"bag.busy"]=@1;inventoryState[@"bag.result"]=@0;inventoryState[@"fixture.writes"]=@([inventoryState[@"fixture.writes"]intValue]+1);}
        if([name hasPrefix:@"bag_move_checked_"]){DMRemoteFixtureMove(inventoryState,(int)(arg/64),(int)(arg%64));inventoryState[@"fixture.writes"]=@([inventoryState[@"fixture.writes"]intValue]+1);inventoryState[@"bag.result"]=@1;}
        done(YES,[inventoryState copy]);
    }
    if([name isEqual:@"bag_sort"])dispatch_after(dispatch_time(DISPATCH_TIME_NOW,150*NSEC_PER_MSEC),dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{@synchronized(inventoryState){inventoryState[@"bag.busy"]=@0;inventoryState[@"bag.result"]=@1;}});
}
- (void)image:(NSString *)key completion:(void (^)(NSData *,NSUInteger,NSUInteger))done{
    if(![key isEqual:@"module:acnh/fixture"]){NSDictionary *image=DMRemoteFixtureImage(key);done(image[@"data"],[image[@"width"]unsignedIntegerValue],[image[@"height"]unsignedIntegerValue]);return;}
    const uint8_t pixels[]={255,0,0,255,0,255,0,128,0,0,255,255,128,64,32,64};done([NSData dataWithBytes:pixels length:sizeof pixels],2,2);
}
@end
int main(int argc,const char **argv){@autoreleasepool{
    if(argc!=2)return 2;NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    method_setImplementation(class_getInstanceMethod(object_getClass(UIDevice.currentDevice),@selector(userInterfaceIdiom)),(IMP)deviceIdiom);
    [NSUserDefaults.standardUserDefaults setVolatileDomain:@{@"DmPhoneCompanionHostEnabled":@NO} forName:NSArgumentDomain];
    inventoryState=[@{@"acnh.ready":@1,@"ui.page":@1,@"bag.slots":@20,@"bag.can_write":@1,@"bag.busy":@0,@"bag.result":@0,@"fixture.writes":@0}mutableCopy];
    for(unsigned i=0;i<40;i++)inventoryState[[NSString stringWithFormat:@"bag.%u.token",i]]=[NSString stringWithFormat:@"%016x",i];
    DMRemoteFixtureCatalog(inventoryState);
    DMRemoteCompanionHost *host=[[DMRemoteCompanionHost alloc]initWithDirectory:root];assert(host.supported && !host.enabled);[host pair];
    dispatch_semaphore_t blocked=dispatch_semaphore_create(0),entered=dispatch_semaphore_create(0);
    [NSTimer scheduledTimerWithTimeInterval:.05 repeats:YES block:^(NSTimer *timer){(void)timer;
        NSURL *control=[root URLByAppendingPathComponent:@"control"];NSString *command=[NSString stringWithContentsOfURL:control encoding:NSUTF8StringEncoding error:nil];
        if(command){[NSFileManager.defaultManager removeItemAtURL:control error:nil];
            if([command isEqual:@"background"])[NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
            if([command isEqual:@"block-background"]){
                DMRemoteCompanionServer *server=[host valueForKey:@"server"];dispatch_queue_t queue=[server valueForKey:@"queue"];
                dispatch_async(queue,^{dispatch_semaphore_signal(entered);dispatch_semaphore_wait(blocked,DISPATCH_TIME_FOREVER);});
                assert(!dispatch_semaphore_wait(entered,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC)));
                [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
            }
            if([command isEqual:@"unblock"])dispatch_semaphore_signal(blocked);
            if([command isEqual:@"foreground"])[NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
            if([command isEqual:@"client"])[host setClientMode:YES];
            if([command isEqual:@"host"])[host setClientMode:NO];
            if([command isEqual:@"disable"])[host setEnabled:NO];
            if([command isEqual:@"pair"])[host pair];
            if([command isEqual:@"phone"]){fixtureIdiom=UIUserInterfaceIdiomPhone;[host setEnabled:YES];}
        }
        NSDictionary *info=@{@"port":@(host.port),@"code":host.pairingCode,@"enabled":@(host.enabled),@"connected":@(host.connected),@"supported":@(host.supported),@"status":host.status};
        [[NSJSONSerialization dataWithJSONObject:info options:0 error:nil]writeToURL:[root URLByAppendingPathComponent:@"ready.json"] atomically:YES];
    }];
    [[NSRunLoop mainRunLoop]run];
}return 0;}
