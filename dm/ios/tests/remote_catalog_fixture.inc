// Owned labels and vector pixels for native UI/transport checks; no game assets.
#include <math.h>
static void DMRemoteFixtureCritters(NSMutableDictionary *state,int kind){
    state[@"crit.kind"]=@(kind);state[@"crit.n"]=@(kind==2?40:80);state[@"crit.total"]=state[@"crit.n"];state[@"crit.caught"]=@25;state[@"crit.donated"]=@12;
    state[@"crit.availability_known"]=@1;state[@"crit.now.h"]=@10;state[@"crit.now.month"]=@6;
    for(int i=0;i<80;i++){
        NSString *k=[NSString stringWithFormat:@"crit.%d.",i];
        state[[k stringByAppendingString:@"uid"]]=@(i);state[[k stringByAppendingString:@"name"]]=[NSString stringWithFormat:@"%@ %02d",@[@"Meadow moth",@"River fish",@"Sea shell"][kind],i+1];
        state[[k stringByAppendingString:@"icon"]]=[NSString stringWithFormat:@"module:acnh/owned/critter/%d/%d",kind,i];
        state[[k stringByAppendingString:@"state"]]=@(i<12?2:i<25?1:0);state[[k stringByAppendingString:@"hours"]]=@(i%3==0?0:i%2?0x7fff0:0xf0000f);
    }
}
static void DMRemoteFixtureRecipe(NSMutableDictionary *state,int index){
    state[@"diy.sel.uid"]=@(101+index);state[@"diy.sel.n"]=@2;
    state[@"diy.sel.name"]=state[[NSString stringWithFormat:@"diy.%d.name",index]];
    for(int i=0;i<2;i++){
        NSString *k=[NSString stringWithFormat:@"diy.sel.m%d.",i];
        state[[k stringByAppendingString:@"name"]]=i?@"Stone":@"Oak wood";state[[k stringByAppendingString:@"icon"]]=[NSString stringWithFormat:@"module:acnh/owned/item/%d",i];
        state[[k stringByAppendingString:@"need"]]=@(i?2:5);state[[k stringByAppendingString:@"have"]]=@(index%3==0?(i?3:8):index%3==1?1:0);state[[k stringByAppendingString:@"stor"]]=@(index%3==1?8:0);
    }
}
static void DMRemoteFixtureCatalog(NSMutableDictionary *state){
    state[@"island.name"]=@"Breeze Island";state[@"player.name"]=@"Alex";state[@"player.x"]=@650;state[@"player.z"]=@650;
    state[@"map.base.key"]=@"module:acnh/owned/map";state[@"map.pin.key"]=@"module:acnh/owned/pin";
    NSArray *names=@[@"Oak wood",@"Fishing rod",@"Linen shirt",@"Wooden stool",@"Stone",@"Soft wood",@"Garden bench",@"Leaf",@"Iron nugget",@"Canvas hat",@"Watering can",@"Clay"];
    for(int i=0;i<40;i++){
        NSString *k=[NSString stringWithFormat:@"bag.%d.",i];BOOL filled=i<12;
        state[[k stringByAppendingString:@"name"]]=filled?names[i]:@"";state[[k stringByAppendingString:@"count"]]=@(filled?(i%4==0?8:1):0);
        state[[k stringByAppendingString:@"icon"]]=filled?[NSString stringWithFormat:@"module:acnh/owned/item/%d",i]:@"";
        state[[k stringByAppendingString:@"group"]]=@(i==1 || i==10?1:i==2 || i==9?2:i==3 || i==6?3:0);
        state[[k stringByAppendingString:@"fav"]]=@(i==1);state[[k stringByAppendingString:@"stack_max"]]=@(i%4==0?30:1);
    }
    DMRemoteFixtureCritters(state,0);
    state[@"diy.n"]=@12;state[@"diy.known"]=@12;state[@"diy.storage_enabled"]=@1;state[@"diy.sel.uid"]=@(-1);state[@"diy.cat"]=@0;state[@"diy.filter"]=@0;
    for(int i=0;i<12;i++){
        NSString *k=[NSString stringWithFormat:@"diy.%d.",i];state[[k stringByAppendingString:@"uid"]]=@(101+i);
        state[[k stringByAppendingString:@"name"]]=[NSString stringWithFormat:@"%@ %02d",@[@"Wooden stool",@"Garden bench",@"Leaf umbrella"][i%3],i+1];
        state[[k stringByAppendingString:@"icon"]]=[NSString stringWithFormat:@"module:acnh/owned/recipe/%d",i];state[[k stringByAppendingString:@"category"]]=@(i%3==2?7:2);
        state[[k stringByAppendingString:@"craft"]]=@(i%3==0?1:i%3==1?2:0);state[[k stringByAppendingString:@"made"]]=@(i%2);state[[k stringByAppendingString:@"fav"]]=@(i%4==0);
    }
}
static void DMRemoteFixtureRead(NSMutableDictionary *state,NSString *name,int64_t value){
    if([name isEqual:@"ui_open"])state[@"ui.page"]=@(value);
    if([name isEqual:@"crit_kind"]){DMRemoteFixtureCritters(state,(int)value);state[@"fixture.crit_actions"]=@([state[@"fixture.crit_actions"]intValue]+1);}
    if([name isEqual:@"crit_filter"])state[@"crit.filter"]=@(value);
    if([name isEqual:@"diy_cat"])state[@"diy.cat"]=@(value);
    if([name isEqual:@"diy_filter"])state[@"diy.filter"]=@(value);
    if([name isEqual:@"diy_sel"] && value>=0 && value<12)DMRemoteFixtureRecipe(state,(int)value);
}
static void DMRemoteFixtureMove(NSMutableDictionary *state,int from,int to){
    for(NSString *field in @[@"token",@"name",@"icon",@"count",@"group",@"stack_max",@"fav"]){
        NSString *a=[NSString stringWithFormat:@"bag.%d.%@",from,field],*b=[NSString stringWithFormat:@"bag.%d.%@",to,field];
        id value=state[a];state[a]=state[b];state[b]=value;
    }
}
static NSDictionary *DMRemoteFixtureImage(NSString *key){
    if(![key hasPrefix:@"module:acnh/owned/"])return nil;
    BOOL map=[key hasSuffix:@"/map"];unsigned w=map?320:64,h=map?276:64;
    NSMutableData *data=[NSMutableData dataWithLength:w*h*4];uint8_t *p=data.mutableBytes;unsigned tint=(unsigned)key.hash%3;
    for(unsigned y=0;y<h;y++)for(unsigned x=0;x<w;x++){
        uint8_t *c=p+(y*w+x)*4;
        if(map){double dx=(x-w*.5)/(w*.42),dy=(y-h*.5)/(h*.39),r=dx*dx+dy*dy;
            c[0]=r<.85?140:r<1?229:202;c[1]=r<.85?184:r<1?215:225;c[2]=r<.85?132:r<1?165:221;c[3]=255;
            if(r<.85 && fabs((double)x-w*.5-18*sin(y*.045))<5){c[0]=121;c[1]=186;c[2]=192;}
        }else{double dx=(x-32.)/22.,dy=(y-30.)/24.;if(dx*dx+dy*dy<1){c[0]=tint==0?99:tint==1?225:126;c[1]=tint==0?166:tint==1?168:157;c[2]=tint==0?132:tint==1?103:193;c[3]=255;}}
    }
    return @{@"data":data,@"width":@(w),@"height":@(h)};
}
