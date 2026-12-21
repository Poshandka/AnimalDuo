// Owned synthetic data exercises the production TLS listener without a guest.
#import "../../host/remote_companion.h"
#include <assert.h>
#include "remote_catalog_fixture.inc"
@interface DMRemoteCompanionServer (FixtureWire)
- (void)send:(NSDictionary *)object peer:(id)peer completion:(void (^)(void))completion;
@end
@interface DMRemoteLegacyFixtureServer:DMRemoteCompanionServer
@end
@implementation DMRemoteLegacyFixtureServer
- (void)send:(NSDictionary *)object peer:(id)peer completion:(void (^)(void))completion{
    if([object[@"type"]isEqual:@"hello"]){NSMutableDictionary *legacy=[object mutableCopy];[legacy removeObjectForKey:@"pages"];[legacy removeObjectForKey:@"catalog"];object=legacy;}
    [super send:object peer:peer completion:completion];
}
@end
int main(int argc,const char **argv){@autoreleasepool{
    if(argc!=2)return 2;NSURL *directory=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    NSMutableDictionary *state=[@{@"acnh.ready":@1,@"ui.page":@1,@"island.name":@"Fixture Island",@"bag.slots":@20,@"bag.can_write":@1,@"bag.busy":@0,@"bag.result":@0,@"fixture.writes":@0}mutableCopy];
    for(unsigned i=0;i<40;i++){state[[NSString stringWithFormat:@"bag.%u.token",i]]=[NSString stringWithFormat:@"%016x",i];state[[NSString stringWithFormat:@"bag.%u.name",i]]=[NSString stringWithFormat:@"Synthetic item %u",i];}
    DMRemoteFixtureCatalog(state);
    __block BOOL visible=NO;
    Class serverClass=getenv("DM_FIXTURE_LEGACY")?DMRemoteLegacyFixtureServer.class:DMRemoteCompanionServer.class;
    DMRemoteCompanionServer *server=[[serverClass alloc]initWithDirectory:directory reader:^NSDictionary *{@synchronized(state){return [state copy];}} action:^(NSString *name,int64_t arg,NSDictionary *expected,void (^done)(BOOL,NSDictionary *)){
        @synchronized(state){for(NSString *key in expected)if(![expected[key]isEqual:state[key]]){done(NO,[state copy]);return;}
            DMRemoteFixtureRead(state,name,arg);
            if([name isEqual:@"bag_sort"]){state[@"bag.busy"]=@1;state[@"bag.result"]=@0;state[@"fixture.writes"]=@([state[@"fixture.writes"]intValue]+1);}
            if([name hasPrefix:@"bag_move_checked_"]){DMRemoteFixtureMove(state,(int)(arg/64),(int)(arg%64));state[@"fixture.writes"]=@([state[@"fixture.writes"]intValue]+1);state[@"bag.result"]=@1;}
            done(YES,[state copy]);
        }
        if([name isEqual:@"bag_sort"])dispatch_after(dispatch_time(DISPATCH_TIME_NOW,150*NSEC_PER_MSEC),dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{@synchronized(state){state[@"bag.busy"]=@0;state[@"bag.result"]=@1;}});
    } image:^(NSString *key,void (^done)(NSData *,NSUInteger,NSUInteger)){
        if(![key isEqual:@"module:acnh/fixture"]){NSDictionary *image=DMRemoteFixtureImage(key);done(image[@"data"],[image[@"width"]unsignedIntegerValue],[image[@"height"]unsignedIntegerValue]);return;}
        const uint8_t rgba[]={255,0,0,255,0,255,0,128,0,0,255,255,128,64,32,64};done([NSData dataWithBytes:rgba length:16],2,2);
    } visibility:^(BOOL value){visible=value;(void)visible;}];
    __block NSString *code=[server openPairing];server.statusChanged=^(NSString *status,uint16_t port){NSDictionary *info=@{@"port":@(port),@"code":code,@"status":status};[[NSJSONSerialization dataWithJSONObject:info options:0 error:nil]writeToURL:[directory URLByAppendingPathComponent:@"ready.json"] atomically:YES];};
    [NSTimer scheduledTimerWithTimeInterval:.05 repeats:YES block:^(NSTimer *timer){(void)timer;
        NSURL *file=[directory URLByAppendingPathComponent:@"control"];NSString *command=[NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:nil];
        if(command){[NSFileManager.defaultManager removeItemAtURL:file error:nil];if([command isEqual:@"pause"])[server stop];if([command isEqual:@"resume"])[server start];if([command isEqual:@"pair"]){code=[server openPairing];[[NSJSONSerialization dataWithJSONObject:@{@"port":[server valueForKey:@"port"],@"code":code} options:0 error:nil]writeToURL:[directory URLByAppendingPathComponent:@"ready.json"] atomically:YES];}}
    }];
    [server start];[[NSRunLoop mainRunLoop]run];
}return 0;}
