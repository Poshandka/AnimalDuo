// SPDX-License-Identifier: GPL-3.0-or-later
#import <UIKit/UIKit.h>
#include <stdatomic.h>
#import "NativePresentationOrientation.h"

// Startup settings and their presentations follow UIKit until a guest starts.
// A remote-only session also follows UIKit, independent of the local game mask.
static _Atomic bool guestStarted,remotePresented;
bool dm_native_presentation_active(void) {
    return !atomic_load(&guestStarted) || atomic_load(&remotePresented);
}
static void refreshOrientation(void) {
    NSCAssert(NSThread.isMainThread,@"Presentation orientation belongs to the main thread");
    for(UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if(![scene isKindOfClass:UIWindowScene.class])continue;
        for(UIWindow *window in ((UIWindowScene *)scene).windows) {
            for(UIViewController *controller=window.rootViewController;controller;controller=controller.presentedViewController)
                [controller setNeedsUpdateOfSupportedInterfaceOrientations];
        }
    }
    // Supported masks select the legal direction. Explicit scene geometry
    // preferences can survive a dismissal and fight the next presentation.
}
void dm_native_game_started(void) {
    bool before=dm_native_presentation_active();
    atomic_store(&guestStarted,true);
    if(before!=dm_native_presentation_active())refreshOrientation();
}
void dm_remote_orientation(bool active) {
    bool before=dm_native_presentation_active();
    atomic_store(&remotePresented,active);
    if(before!=dm_native_presentation_active())refreshOrientation();
}
