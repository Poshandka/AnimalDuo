// SPDX-License-Identifier: GPL-3.0-or-later
// Length-prefixed JSON over TLS. One authenticated phone, bounded queues and
// request history; a reconnect can query an operation but cannot replay a write.
#import "remote_companion.h"
#import <Network/Network.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>
#import <ImageIO/ImageIO.h>
#include <sys/stat.h>

static const NSUInteger WireLimit=12u<<20, RequestLimit=16u<<10;
static NSData *randomBytes(NSUInteger n){NSMutableData *d=[NSMutableData dataWithLength:n];return SecRandomCopyBytes(kSecRandomDefault,n,d.mutableBytes)==errSecSuccess ? d:nil;}
static NSString *digest(NSData *d){unsigned char h[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,h);return [[NSData dataWithBytes:h length:sizeof h]base64EncodedStringWithOptions:0];}
static BOOL sameSecret(NSString *a,NSString *b){NSData *x=[a dataUsingEncoding:NSUTF8StringEncoding],*y=[b dataUsingEncoding:NSUTF8StringEncoding];if(x.length!=y.length || !x.length)return NO;const uint8_t *p=x.bytes,*q=y.bytes;uint8_t diff=0;for(NSUInteger i=0;i<x.length;i++)diff|=p[i]^q[i];return diff==0;}
static NSData *der(uint8_t tag,NSData *body){NSMutableData *d=[NSMutableData dataWithBytes:&tag length:1];NSUInteger n=body.length;if(n<128){uint8_t b=n;[d appendBytes:&b length:1];}else{uint8_t b[5],k=0;while(n){b[4-k++]=n&255;n>>=8;}uint8_t lead=0x80|k;[d appendBytes:&lead length:1];[d appendBytes:b+5-k length:k];}[d appendData:body];return d;}
static NSData *join(NSArray<NSData *> *parts){NSMutableData *d=[NSMutableData new];for(NSData *p in parts)[d appendData:p];return d;}
static NSData *hex(const char *s){NSMutableData *d=[NSMutableData new];while(*s){unsigned v=0;sscanf(s,"%2x",&v);uint8_t b=v;[d appendBytes:&b length:1];s+=2;}return d;}
static NSData *seq(NSArray<NSData *> *parts){return der(0x30,join(parts));}
static NSData *bitString(NSData *body){uint8_t zero=0;return der(3,join(@[[NSData dataWithBytes:&zero length:1],body]));}
static NSData *certificate(SecKeyRef key){
    // Minimal self-signed P-256 X.509 identity. Trust is established by the code
    // proof bound to this public key, then pinned on subsequent connections.
    NSData *algorithm=seq(@[der(6,hex("2a8648ce3d040302"))]);
    NSData *name=seq(@[der(0x31,seq(@[der(6,hex("550403")),der(12,[@"AnimalDuo phone companion" dataUsingEncoding:NSUTF8StringEncoding])]))]);
    SecKeyRef pub=SecKeyCopyPublicKey(key);NSData *point=CFBridgingRelease(SecKeyCopyExternalRepresentation(pub,NULL));CFRelease(pub);
    if(!point)return nil;
    NSData *spki=seq(@[seq(@[der(6,hex("2a8648ce3d0201")),der(6,hex("2a8648ce3d030107"))]),bitString(point)]);
    NSMutableData *serial=[randomBytes(16)mutableCopy];if(!serial)return nil;
    ((uint8_t *)serial.mutableBytes)[0]=(((uint8_t *)serial.mutableBytes)[0]&0x7f)|1;
    NSData *tbs=seq(@[der(0xa0,der(2,hex("02"))),der(2,serial),algorithm,name,seq(@[der(0x18,[@"20200101000000Z" dataUsingEncoding:NSASCIIStringEncoding]),der(0x18,[@"21200101000000Z" dataUsingEncoding:NSASCIIStringEncoding])]),name,spki]);
    NSData *sig=CFBridgingRelease(SecKeyCreateSignature(key,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,(__bridge CFDataRef)tbs,NULL));
    return sig ? seq(@[tbs,algorithm,bitString(sig)]):nil;
}
static NSString *inventory(NSDictionary *s){NSMutableArray *a=[NSMutableArray arrayWithObjects:s[@"bag.slots"]?:@0,s[@"live.slot"]?:@0,s[@"island.name"]?:@"",s[@"player.name"]?:@"",nil];for(unsigned i=0;i<40;i++)[a addObject:s[[NSString stringWithFormat:@"bag.%u.token",i]]?:@""];return digest([NSJSONSerialization dataWithJSONObject:a options:0 error:nil]);}
static BOOL identifier(id s){return [s isKindOfClass:NSString.class] && [(NSString *)s length]<=64 && [[NSUUID alloc]initWithUUIDString:s]!=nil;}
static BOOL imageKey(id s){if(![s isKindOfClass:NSString.class] || [s length]>2048 || ![s hasPrefix:@"module:acnh/"])return NO;NSString *lower=[s lowercaseString];return [lower rangeOfString:@".."].location==NSNotFound && [lower rangeOfString:@"%2e"].location==NSNotFound && [lower rangeOfString:@"%2f"].location==NSNotFound;}

@interface DMRemotePeer:NSObject
@property nw_connection_t connection;
@property NSMutableData *buffer;
@property NSString *nonce,*client;
@property BOOL authenticated,closed,stateSending;
@property NSUInteger queued,images;
@property double lastRequest,lastState;
@property NSDictionary *lastSnapshot;
@end
@implementation DMRemotePeer
@end

@interface DMRemoteCompanionServer ()
@property NSURL *directory;
@property DMRemoteReader reader;
@property DMRemoteAction action;
@property DMRemoteImage image;
@property(copy) void (^visibility)(BOOL);
@property dispatch_queue_t queue,assets;
@property nw_listener_t listener;
@property dispatch_source_t timer;
@property NSMutableSet<DMRemotePeer *> *peers;
@property DMRemotePeer *owner;
@property NSMutableDictionary *identity,*operations;
@property NSMutableArray<NSString *> *operationOrder;
@property NSCache<NSString *,NSData *> *imageCache;
@property NSString *epoch,*fingerprint,*pairCode;
@property double pairDeadline;
@property NSUInteger refusals,page;
@property uint16_t port;
@property uint16_t previousPort;
@property NSUInteger listenerGeneration;
@property sec_identity_t tlsIdentity;
@property BOOL enabled,actionPending;
@property int64_t highestSequence;
@end

@implementation DMRemoteCompanionServer
- (instancetype)initWithDirectory:(NSURL *)directory reader:(DMRemoteReader)reader action:(DMRemoteAction)action image:(DMRemoteImage)image visibility:(void (^)(BOOL))visibility{
    if((self=[super init])){_directory=directory;_reader=[reader copy];_action=[action copy];_image=[image copy];_visibility=[visibility copy];_deviceKind=@"Mac";dispatch_queue_attr_t attr=dispatch_queue_attr_make_with_autorelease_frequency(DISPATCH_QUEUE_SERIAL,DISPATCH_AUTORELEASE_FREQUENCY_WORK_ITEM);_queue=dispatch_queue_create("dm.remote.companion",attr);_assets=dispatch_queue_create("dm.remote.images",attr);_peers=[NSMutableSet new];_operations=[NSMutableDictionary new];_operationOrder=[NSMutableArray new];_epoch=NSUUID.UUID.UUIDString;_page=1;_imageCache=[NSCache new];_imageCache.totalCostLimit=32u<<20;_imageCache.countLimit=256;}
    return self;
}
- (BOOL)prepareIdentity{
    [NSFileManager.defaultManager createDirectoryAtURL:self.directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil];chmod(self.directory.fileSystemRepresentation,0700);
    NSURL *file=[self.directory URLByAppendingPathComponent:@"pairing.plist"];
    self.identity=[[NSDictionary dictionaryWithContentsOfURL:file]mutableCopy]?:[NSMutableDictionary new];
    NSDictionary *attrs=@{(__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,(__bridge id)kSecAttrKeySizeInBits:@256};
    NSData *saved=self.identity[@"key"];SecKeyRef key=[saved isKindOfClass:NSData.class] ? SecKeyCreateWithData((__bridge CFDataRef)saved,(__bridge CFDictionaryRef)@{(__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,(__bridge id)kSecAttrKeyClass:(__bridge id)kSecAttrKeyClassPrivate,(__bridge id)kSecAttrKeySizeInBits:@256},NULL):NULL;
    if(!key){key=SecKeyCreateRandomKey((__bridge CFDictionaryRef)attrs,NULL);if(!key)return NO;self.identity=[NSMutableDictionary new];self.identity[@"key"]=CFBridgingRelease(SecKeyCopyExternalRepresentation(key,NULL));self.identity[@"host"]=NSUUID.UUID.UUIDString;}
    SecKeyRef pub=SecKeyCopyPublicKey(key);NSData *point=CFBridgingRelease(SecKeyCopyExternalRepresentation(pub,NULL));CFRelease(pub);self.fingerprint=digest(point);
    NSData *cert=certificate(key);SecCertificateRef c=cert ? SecCertificateCreateWithData(NULL,(__bridge CFDataRef)cert):NULL;SecIdentityRef identity=c ? SecIdentityCreate(NULL,c,key):NULL;
    if(c)CFRelease(c);CFRelease(key);if(!identity)return NO;self.tlsIdentity=sec_identity_create(identity);CFRelease(identity);return [self persistIdentity];
}
- (BOOL)persistIdentity{NSURL *file=[self.directory URLByAppendingPathComponent:@"pairing.plist"];BOOL ok=[self.identity writeToURL:file atomically:YES];if(ok)chmod(file.fileSystemRepresentation,0600);return ok;}
- (void)status:(NSString *)s{void (^cb)(NSString *,uint16_t)=self.statusChanged;if(cb){uint16_t port=self.port;dispatch_async(dispatch_get_main_queue(),^{cb(s,port);});}}
- (void)start{dispatch_async(self.queue,^{
    if(self.enabled)return;if(![self prepareIdentity]){[self status:@"Could not create a secure companion identity."];return;}self.enabled=YES;
    nw_parameters_t params=nw_parameters_create_secure_tcp(^(nw_protocol_options_t tls){sec_protocol_options_t s=nw_tls_copy_sec_protocol_options(tls);sec_protocol_options_set_local_identity(s,self.tlsIdentity);sec_protocol_options_set_min_tls_protocol_version(s,tls_protocol_version_TLSv12);},NW_PARAMETERS_DEFAULT_CONFIGURATION);
    nw_parameters_set_reuse_local_address(params,true);
    NSString *port=self.previousPort?[NSString stringWithFormat:@"%u",self.previousPort]:nil;
    self.listener=port?nw_listener_create_with_port(port.UTF8String,params):nw_listener_create(params);if(!self.listener){self.enabled=NO;[self status:@"Could not start phone companion."];return;}
    NSUInteger listenerGeneration=++self.listenerGeneration;
    nw_listener_set_queue(self.listener,self.queue);
    nw_advertise_descriptor_t advertisement=nw_advertise_descriptor_create_bonjour_service(self.advertisedName.UTF8String,"_animalduo._tcp","local.");nw_listener_set_advertise_descriptor(self.listener,advertisement);
    __weak DMRemoteCompanionServer *weak=self;
    nw_listener_set_state_changed_handler(self.listener,^(nw_listener_state_t state,nw_error_t error){DMRemoteCompanionServer *s=weak;if(!s || s.listenerGeneration!=listenerGeneration || !s.listener)return;if(state==nw_listener_state_ready){s.port=nw_listener_get_port(s.listener);s.previousPort=s.port;[s status:@"Phone companion is ready."];}else if(state==nw_listener_state_failed){(void)error;[s stop];[s status:@"Phone companion could not listen. Check Local Network permission."];}});
    nw_listener_set_new_connection_handler(self.listener,^(nw_connection_t c){DMRemoteCompanionServer *s=weak;if(!s || !s.enabled || s.listenerGeneration!=listenerGeneration){nw_connection_cancel(c);return;}[s accept:c];});nw_listener_start(self.listener);
    self.timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,self.queue);dispatch_source_set_timer(self.timer,DISPATCH_TIME_NOW,200*NSEC_PER_MSEC,20*NSEC_PER_MSEC);dispatch_source_set_event_handler(self.timer,^{[weak tick];});dispatch_resume(self.timer);
});}
- (void)stop{dispatch_async(self.queue,^{self.enabled=NO;++self.listenerGeneration;self.pairDeadline=0;self.pairCode=nil;if(self.listener)nw_listener_cancel(self.listener);self.listener=nil;if(self.timer)dispatch_source_cancel(self.timer);self.timer=nil;for(DMRemotePeer *p in self.peers.allObjects)[self close:p];self.port=0;self.visibility(NO);[self status:@"Phone companion is off."];});}
- (NSString *)openPairing{
    uint32_t random=0;do{if(SecRandomCopyBytes(kSecRandomDefault,sizeof random,&random)!=errSecSuccess)return @"";}while(random>=4294000000u);
    NSString *code=[NSString stringWithFormat:@"%06u",random%1000000];dispatch_async(self.queue,^{self.pairCode=code;self.pairDeadline=NSProcessInfo.processInfo.systemUptime+120;self.refusals=0;});return code;
}
- (void)accept:(nw_connection_t)c{
    if(self.peers.count>=4){nw_connection_cancel(c);return;}DMRemotePeer *p=[DMRemotePeer new];p.connection=c;p.buffer=[NSMutableData new];p.nonce=[randomBytes(32)base64EncodedStringWithOptions:0];p.lastRequest=NSProcessInfo.processInfo.systemUptime;[self.peers addObject:p];nw_connection_set_queue(c,self.queue);
    __weak DMRemoteCompanionServer *weak=self;__weak DMRemotePeer *wp=p;
    nw_connection_set_state_changed_handler(c,^(nw_connection_state_t state,nw_error_t error){DMRemotePeer *peer=wp;DMRemoteCompanionServer *s=weak;if(!peer || !s)return;if(state==nw_connection_state_ready){[s send:@{@"type":@"hello",@"version":@1,@"host":s.identity[@"host"],@"epoch":s.epoch,@"fingerprint":s.fingerprint,@"nonce":peer.nonce,@"device":s.deviceKind,@"pages":@[@1,@2,@3,@4],@"catalog":@1} peer:peer completion:nil];[s receive:peer];}else if(state==nw_connection_state_failed || state==nw_connection_state_cancelled){(void)error;[s close:peer];}});nw_connection_start(c);
}
- (void)close:(DMRemotePeer *)p{if(!p || p.closed)return;p.closed=YES;nw_connection_cancel(p.connection);[self.peers removeObject:p];if(self.owner==p){self.owner=nil;self.visibility(NO);[self status:@"Phone disconnected. Waiting for reconnection."];}}
- (void)send:(NSDictionary *)object peer:(DMRemotePeer *)p completion:(void (^)(void))completion{
    if(p.closed)return;NSData *json=[NSJSONSerialization dataWithJSONObject:object options:0 error:nil];if(!json || json.length>WireLimit || p.queued+json.length>2*WireLimit){[self close:p];return;}
    uint32_t n=htonl((uint32_t)json.length);NSMutableData *frame=[NSMutableData dataWithBytes:&n length:4];[frame appendData:json];p.queued+=frame.length;
    dispatch_data_t data=dispatch_data_create(frame.bytes,frame.length,self.queue,^{(void)frame;});
    nw_connection_send(p.connection,data,NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT,true,^(nw_error_t error){p.queued-=frame.length;if(error)[self close:p];if(completion)completion();});
}
- (void)receive:(DMRemotePeer *)p{
    if(p.closed)return;nw_connection_receive(p.connection,1,RequestLimit,^(dispatch_data_t data,nw_content_context_t context,bool complete,nw_error_t error){(void)context;if(p.closed)return;
        if(data)dispatch_data_apply(data,^bool(dispatch_data_t region,size_t offset,const void *bytes,size_t size){(void)region;(void)offset;[p.buffer appendBytes:bytes length:size];return true;});
        while(p.buffer.length>=4){uint32_t be;memcpy(&be,p.buffer.bytes,4);NSUInteger size=ntohl(be);if(!size || size>RequestLimit){[self close:p];return;}if(p.buffer.length<size+4)break;NSData *body=[p.buffer subdataWithRange:NSMakeRange(4,size)];[p.buffer replaceBytesInRange:NSMakeRange(0,size+4) withBytes:NULL length:0];id request=[NSJSONSerialization JSONObjectWithData:body options:0 error:nil];if(![request isKindOfClass:NSDictionary.class]){[self close:p];return;}[self request:request peer:p];if(p.closed)return;}
        if(error || complete){[self close:p];return;}[self receive:p];
    });
}
- (void)reply:(NSString *)request status:(NSString *)status peer:(DMRemotePeer *)p{[self send:@{@"type":@"reply",@"id":request?:@"",@"status":status} peer:p completion:nil];}
- (void)authenticate:(DMRemotePeer *)p{
    if(self.owner && self.owner!=p)[self close:self.owner];self.owner=p;p.authenticated=YES;p.lastSnapshot=nil;self.page=1;self.visibility(YES);
    self.action(@"ui_open",1,@{},^(BOOL ok,NSDictionary *s){(void)ok;(void)s;});
    [self send:@{@"type":@"ready",@"host":self.identity[@"host"],@"epoch":self.epoch,@"client":p.client,@"sequence":@(self.highestSequence)} peer:p completion:nil];[self status:@"Phone connected."];
}
- (void)openPage:(NSInteger)page peer:(DMRemotePeer *)p request:(NSString *)rid step:(NSUInteger)step {
    NSArray<NSString *> *names=page==4?@[@"ui_open",@"diy_cat",@"diy_filter"]:page==3?@[@"ui_open",@"crit_filter"]:@[@"ui_open"];
    if(p.closed || self.owner!=p){self.actionPending=NO;return;}
    self.action(names[step],step==0?page:0,@{},^(BOOL ok,NSDictionary *snapshot){(void)snapshot;dispatch_async(self.queue,^{
        if(ok && step+1<names.count)[self openPage:page peer:p request:rid step:step+1];
        else{self.actionPending=NO;p.lastSnapshot=nil;[self reply:rid status:ok?@"ok":@"not_ready" peer:p];}
    });});
}
- (void)request:(NSDictionary *)r peer:(DMRemotePeer *)p{
    p.lastRequest=NSProcessInfo.processInfo.systemUptime;NSString *type=[r[@"type"]isKindOfClass:NSString.class]?r[@"type"]:@"";
    if(!p.authenticated){
        NSString *client=r[@"client"];if(!identifier(client)){[self close:p];return;}
        if([type isEqual:@"auth"] && [client isEqual:self.identity[@"client"]] && [r[@"token"]isKindOfClass:NSString.class] && sameSecret(r[@"token"],self.identity[@"token"])){p.client=client;[self authenticate:p];return;}
        if([type isEqual:@"pair"] && self.pairCode && p.lastRequest<self.pairDeadline && self.refusals<5){
            NSString *message=[NSString stringWithFormat:@"%@|%@|%@",p.nonce,client,self.fingerprint];NSData *d=[message dataUsingEncoding:NSUTF8StringEncoding],*key=[self.pairCode dataUsingEncoding:NSUTF8StringEncoding];uint8_t h[CC_SHA256_DIGEST_LENGTH];CCHmac(kCCHmacAlgSHA256,key.bytes,key.length,d.bytes,d.length,h);NSString *expected=[[NSData dataWithBytes:h length:sizeof h]base64EncodedStringWithOptions:0];
            if([r[@"proof"]isKindOfClass:NSString.class] && sameSecret(r[@"proof"],expected)){
                NSString *token=[randomBytes(32)base64EncodedStringWithOptions:0];if(!token){[self close:p];return;}self.identity[@"client"]=client;self.identity[@"token"]=token;
                if(![self persistIdentity]){[self close:p];return;}self.pairDeadline=0;self.pairCode=nil;self.operations=[NSMutableDictionary new];self.operationOrder=[NSMutableArray new];
                [self send:@{@"type":@"paired",@"host":self.identity[@"host"],@"fingerprint":self.fingerprint,@"token":token} peer:p completion:nil];p.client=client;[self authenticate:p];return;
            }++self.refusals;
        }
        [self send:@{@"type":@"error",@"status":@"pairing_required"} peer:p completion:^{[self close:p];}];return;
    }
    NSString *rid=r[@"id"];if(!identifier(rid)){[self close:p];return;}
    if([type isEqual:@"ping"]){[self reply:rid status:@"ok" peer:p];return;}
    if([type isEqual:@"page"]){NSInteger page=[r[@"page"]isKindOfClass:NSNumber.class]?[r[@"page"]integerValue]:0;if(page<1 || page>4){[self reply:rid status:@"unsupported" peer:p];return;}if(self.actionPending){[self reply:rid status:@"busy" peer:p];return;}
        self.page=page;p.lastSnapshot=nil;self.actionPending=YES;[self openPage:page peer:p request:rid step:0];return;
    }
    if([type isEqual:@"image"]){NSString *key=r[@"key"];if(!imageKey(key) || p.images>=2){[self reply:rid status:@"invalid_image" peer:p];return;}NSData *cached=[self.imageCache objectForKey:key];if(cached){[self send:@{@"type":@"image",@"id":rid,@"png":[cached base64EncodedStringWithOptions:0]} peer:p completion:nil];return;}
        ++p.images;self.image(key,^(NSData *pixels,NSUInteger w,NSUInteger h){dispatch_async(self.assets,^{@autoreleasepool{
            NSMutableData *png=[NSMutableData new];if(pixels && w && h && w<=4096 && h<=4096 && w*h<=8u*1024*1024 && pixels.length==w*h*4){CGDataProviderRef provider=CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);CGColorSpaceRef color=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);CGImageRef im=CGImageCreate(w,h,8,32,w*4,color,kCGImageAlphaLast|kCGBitmapByteOrder32Big,provider,NULL,false,kCGRenderingIntentDefault);CGImageDestinationRef dst=im?CGImageDestinationCreateWithData((__bridge CFMutableDataRef)png,CFSTR("public.png"),1,NULL):NULL;if(dst){CGImageDestinationAddImage(dst,im,NULL);if(!CGImageDestinationFinalize(dst))[png setLength:0];CFRelease(dst);}if(im)CGImageRelease(im);CGColorSpaceRelease(color);CGDataProviderRelease(provider);}
            dispatch_async(self.queue,^{--p.images;if(png.length && png.length<(8u<<20)){[self.imageCache setObject:png forKey:key cost:png.length];[self send:@{@"type":@"image",@"id":rid,@"png":[png base64EncodedStringWithOptions:0]} peer:p completion:nil];}else [self reply:rid status:@"image_unavailable" peer:p];});
        }});});return;
    }
    if([type isEqual:@"operation"]){NSDictionary *op=self.operations[rid];if(op)[self send:op peer:p completion:nil];else [self reply:rid status:@"unknown_operation" peer:p];return;}
    if(![type isEqual:@"action"]){[self reply:rid status:@"unsupported" peer:p];return;}
    NSDictionary *old=self.operations[rid];if(old){[self send:old peer:p completion:nil];return;}
    NSString *name=[r[@"action"]isKindOfClass:NSString.class]?r[@"action"]:@"";NSNumber *arg=[r[@"argument"]isKindOfClass:NSNumber.class]?r[@"argument"]:nil;
    BOOL move=[name hasPrefix:@"bag_move_checked_"] && name.length==50;
    NSSet *readActions=[NSSet setWithArray:@[@"res_sel",@"bag_sel",@"crit_kind",@"crit_filter",@"crit_sel",@"crit_kind_step",@"diy_sel",@"bag_cancel",@"bag_card_tap"]];BOOL mutating=move || [name isEqual:@"bag_sort"];
    if(!arg || name.length>128 || (!mutating && ![readActions containsObject:name]) || ![r[@"epoch"]isEqual:self.epoch]){[self reply:rid status:@"unsupported" peer:p];return;}
    int64_t value=arg.longLongValue;
    BOOL valid=arg.doubleValue==(double)value;
    if(move)valid=valid && value>=0 && value/64<40 && value%64<40;
    else if([name isEqual:@"bag_sel"])valid=valid && self.page==2 && value>=-1 && value<40;
    else if([name isEqual:@"res_sel"])valid=valid && self.page==1 && value>=-1 && value<10;
    else if([name isEqual:@"crit_kind"])valid=valid && self.page==3 && value>=0 && value<3;
    else if([name isEqual:@"crit_filter"])valid=valid && self.page==3 && value>=0 && value<3;
    else if([name isEqual:@"crit_sel"])valid=valid && self.page==3 && value>=-1 && value<160;
    else if([name isEqual:@"crit_kind_step"])valid=valid && self.page==3 && (value==-1 || value==1);
    else if([name isEqual:@"diy_sel"])valid=valid && self.page==4 && value>=0 && value<MIN(2048,[self.reader()[@"diy.n"]integerValue]);
    else valid=valid && value==0;
    if(!valid){[self reply:rid status:@"unsupported" peer:p];return;}
    if(self.actionPending){[self reply:rid status:@"busy" peer:p];return;}
    int64_t sequence=[r[@"sequence"]isKindOfClass:NSNumber.class]?[r[@"sequence"]longLongValue]:0;
    if(mutating && sequence<=self.highestSequence){[self reply:rid status:@"expired_operation" peer:p];return;}
    NSDictionary *snapshot=self.reader();NSMutableDictionary *expected=[NSMutableDictionary new];
    if(mutating){if(self.page!=2 || [snapshot[@"ui.page"]intValue]!=2 || [snapshot[@"bag.slots"]intValue]<=0 || ![snapshot[@"bag.can_write"]boolValue] || [snapshot[@"bag.busy"]boolValue] || ![r[@"inventory"]isEqual:inventory(snapshot)]){[self reply:rid status:@"inventory_changed" peer:p];return;}
        for(NSString *key in snapshot)if([key hasPrefix:@"bag."] && ([key hasSuffix:@".token"] || [@[@"bag.slots",@"bag.can_write",@"bag.busy"]containsObject:key]))expected[key]=snapshot[key];
        for(NSString *key in @[@"live.slot",@"island.name",@"player.name"])if(snapshot[key])expected[key]=snapshot[key];
    }
    // Retain a tombstone before invoking a game callback. Even if its reply is
    // lost, this ID can never invoke that write a second time in this epoch.
    if(mutating){
        self.highestSequence=sequence;
        while(self.operationOrder.count>=256){NSString *oldest=self.operationOrder.firstObject;[self.operations removeObjectForKey:oldest];[self.operationOrder removeObjectAtIndex:0];}
        [self.operationOrder addObject:rid];self.operations[rid]=@{@"type":@"result",@"id":rid,@"status":@"pending"};
    }self.actionPending=YES;
    self.action(name,arg.longLongValue,expected,^(BOOL accepted,NSDictionary *s){dispatch_async(self.queue,^{self.actionPending=NO;
        NSString *status=accepted ? ([s[@"bag.busy"]boolValue]?@"running":@"completed"):@"refused";
        if(mutating && accepted && ![s[@"bag.busy"]boolValue] && [s[@"bag.result"]intValue]>1)status=@"refused";
        if(mutating){self.operations[rid]=@{@"type":@"result",@"id":rid,@"status":status};[self send:self.operations[rid] peer:p completion:nil];}else [self reply:rid status:accepted?@"ok":@"refused" peer:p];p.lastSnapshot=nil;
    });});
}
- (void)tick{
    double now=NSProcessInfo.processInfo.systemUptime;for(DMRemotePeer *p in self.peers.allObjects)if(now-p.lastRequest>(p.authenticated?20:15))[self close:p];
    DMRemotePeer *p=self.owner;if(!p || p.stateSending || self.actionPending)return;NSDictionary *s=self.reader();
    if([s[@"ui.page"]isKindOfClass:NSNumber.class] && [s[@"ui.page"]unsignedIntegerValue]!=self.page)return;
    if(self.page==2 && ![s[@"bag.busy"]boolValue]){
        for(NSString *rid in self.operationOrder){NSDictionary *op=self.operations[rid];if([op[@"status"]isEqual:@"running"]){NSString *status=[s[@"bag.result"]intValue]==1?@"completed":@"refused";self.operations[rid]=@{@"type":@"result",@"id":rid,@"status":status};[self send:self.operations[rid] peer:p completion:nil];}}
    }
    if([p.lastSnapshot isEqualToDictionary:s] && now-p.lastState<1)return;p.lastState=now;p.lastSnapshot=s;p.stateSending=YES;NSMutableDictionary *values=[s mutableCopy];values[@"bag.can_use"]=@0;
    [self send:@{@"type":@"state",@"epoch":self.epoch,@"page":@(self.page),@"inventory":inventory(s),@"values":values} peer:p completion:^{p.stateSending=NO;}];
}
@end
