#import <UIKit/UIKit.h>
#import "../Sources/NativePresentationOrientation.h"
#include <assert.h>

int main(void){@autoreleasepool{
    assert(dm_native_presentation_active());
    for(unsigned i=0;i<100;i++){
        dm_remote_orientation(true);assert(dm_native_presentation_active());
        dm_remote_orientation(true);assert(dm_native_presentation_active());
        dm_remote_orientation(false);assert(dm_native_presentation_active());
        dm_remote_orientation(false);assert(dm_native_presentation_active());
    }
    dm_remote_orientation(true);
    dm_native_game_started();assert(dm_native_presentation_active());
    dm_remote_orientation(false);assert(!dm_native_presentation_active());
    dm_native_game_started();assert(!dm_native_presentation_active());
    for(unsigned i=0;i<100;i++){
        dm_remote_orientation(true);assert(dm_native_presentation_active());
        dm_remote_orientation(false);assert(!dm_native_presentation_active());
    }
    puts("native presentation: startup settings, repeated remote covers, guest handoff and idempotent orientation ownership PASS");
}return 0;}
