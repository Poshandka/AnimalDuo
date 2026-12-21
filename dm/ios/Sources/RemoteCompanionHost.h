// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface DMRemoteCompanionHost:NSObject
+ (instancetype)shared;
- (instancetype)initWithDirectory:(nullable NSURL *)directory;
@property(readonly) BOOL supported,enabled,connected;
@property(readonly) NSString *status,*pairingCode;
@property(readonly) uint16_t port;
@property(readonly) NSUInteger pairingSeconds;
- (void)setEnabled:(BOOL)enabled;
- (void)setClientMode:(BOOL)client;
- (void)pair;
@end
void dm_remote_host_show(void *presenter);
NS_ASSUME_NONNULL_END
