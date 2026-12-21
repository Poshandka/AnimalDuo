// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
// The transport owns no guest pointers. Providers keep all game access on the
// existing companion worker, including fresh preconditions and write barriers.
typedef NSDictionary * _Nonnull (^DMRemoteReader)(void);
typedef void (^DMRemoteAction)(NSString *, int64_t, NSDictionary *, void (^)(BOOL, NSDictionary *));
typedef void (^DMRemoteImage)(NSString *, void (^)(NSData * _Nullable, NSUInteger, NSUInteger));

@interface DMRemoteCompanionServer : NSObject
- (instancetype)initWithDirectory:(NSURL *)directory reader:(DMRemoteReader)reader action:(DMRemoteAction)action image:(DMRemoteImage)image visibility:(void (^)(BOOL))visibility;
@property(copy, nullable) void (^statusChanged)(NSString *status, uint16_t port);
@property(copy) NSString *deviceKind;
@property(copy, nullable) NSString *advertisedName;
// Pairing is explicit, expires after two minutes and closes after five refusals.
- (void)start;
- (void)stop;
- (NSString *)openPairing;
@end

void dm_remote_companion_mac_menu(void);
NS_ASSUME_NONNULL_END
