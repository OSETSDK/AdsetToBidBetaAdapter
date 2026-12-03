//
//  OSETCustomToBidRewardAdapter.m
//  YhsADSProject
//
//  Created by Shens on 9/7/2025.
//

#import "OSETCustomToBidRewardAdapter.h"

#import <WindFoundation/WindFoundation.h>
#if __has_include(<OSETSDK/OSETSDK.h>)
#import <OSETSDK/OSETSDK.h>
#else
#import <Adset/OSETSDK.h>
#endif
#import "OSETToBidBiddingHelper.h"

NSNotificationName const OSETToBidRewardVerificationDidFailNotification = @"OSETToBidRewardVerificationDidFailNotification";

/** 奖励扩展能力声明，用于兼容尚未公开该属性的旧版ToBid头文件。 */
@protocol OSETToBidRewardInfoMetadata <NSObject>
- (void)setExtraInfo:(NSDictionary<NSString *, id> *)extraInfo;
@end

/** 验奖失败能力声明；调用前仍检查当前平台是否支持。 */
@protocol OSETToBidRewardFailureBridge <NSObject>
- (void)rewardedVideoAd:(id<AWMCustomAdapter>)adapter didRewardFailWithError:(nullable NSError *)error;
@end

@interface OSETCustomToBidRewardAdapter ()<OSETRewardVideoAdDelegate>
@property (nonatomic, weak) id<AWMCustomRewardedVideoAdapterBridge> bridge;
@property (atomic, strong) OSETRewardVideoAd *rewardAd;
@property (nonatomic, strong) AWMParameter *parameter;
@property (nonatomic, assign) BOOL isReady;
@property (nonatomic, assign) BOOL showing;
@end

@implementation OSETCustomToBidRewardAdapter
- (instancetype)initWithBridge:(id<AWMCustomRewardedVideoAdapterBridge>)bridge {
    self = [super init];
    if (self) {
        _bridge = bridge;
    }
    return self;
}
- (BOOL)mediatedAdStatus {
    if(self.rewardAd && self.rewardAd.isAdValid){
        return self.rewardAd.isAdValid;
    }
    return NO;
}
- (void)loadAdWithPlacementId:(NSString *)placementId parameter:(AWMParameter *)parameter {
    self.parameter = parameter;
    self.showing = NO;
    WindMillAdRequest *request = [self.bridge adRequest];
    NSString *osetSlotId = parameter.placementId;
    NSString *userId = [request.userId isKindOfClass:NSString.class] ? request.userId : @"";
    self.rewardAd.delegate = nil;
    self.rewardAd = [[OSETRewardVideoAd alloc] initWithSlotId:osetSlotId withUserId:userId];
    self.rewardAd.delegate = self;
    [self.rewardAd loadRewardAdData];

}

/// 展示广告的方法
/// @param viewController 控制器对象
/// @param parameter 展示广告的参数，由ToBid接入媒体配置
- (void)showAdFromRootViewController:(UIViewController *)viewController parameter:(AWMParameter *)parameter{
    if(!self.showing && self.rewardAd.isAdValid  && viewController){
        self.showing = YES;
        [self.rewardAd showRewardFromRootViewController:viewController];
    } else {
        NSError *error = [NSError errorWithDomain:@"OSETToBidAdapter" code:200014
            userInfo:@{NSLocalizedDescriptionKey: @"广告未就绪或已失效"}];
        if (!viewController) error = [NSError errorWithDomain:@"OSETToBidAdapter" code:200006
            userInfo:@{NSLocalizedDescriptionKey: @"展示控制器为空"}];
        [self.bridge rewardedVideoAdDidShowFailed:self error:error];
    }
}

- (void)didReceiveBidResult:(AWMMediaBidResult *)result {
    OSETToBidReportBidResult(self.rewardAd, result);
}
- (void)destory {
    [self removeRewardAd];
}
- (void)removeRewardAd {
    self.showing = NO;
    self.rewardAd.delegate = nil;
    self.rewardAd = nil;
}

- (void)rewardVideoDidReceiveSuccess:(nonnull id)rewardVideoAd slotId:(nonnull NSString *)slotId {
    if (rewardVideoAd != self.rewardAd) return;
    NSString *price = [NSString stringWithFormat:@"%ld",(long)self.rewardAd.eCPM];
    [self.bridge rewardedVideoAd:self didAdServerResponseWithExt:@{
        WindMillConstant.ECPM : price
    }];
    if (rewardVideoAd != self.rewardAd) return;
    [self.bridge rewardedVideoAdDidLoad:self];
}

- (void)rewardVideoLoadToFailed:(nonnull id)rewardVideoAd error:(nonnull NSError *)error {
    if (rewardVideoAd != self.rewardAd) return;
    if (self.showing) {
        [self.bridge rewardedVideoAdDidShowFailed:self error:error];
    } else {
        [self.bridge rewardedVideoAd:self didLoadFailWithError:error ext:nil];
    }
}

- (void)rewardVideoDidClick:(nonnull id)rewardVideoAd {
    if (rewardVideoAd != self.rewardAd) return;
    [self.bridge rewardedVideoAdDidClick:self];
}
/// 激励视频关闭
- (void)rewardVideoDidClose:(OSETRewardVideoAd *)rewardVideoAd checkString:(NSString *)checkString {
    if (rewardVideoAd != self.rewardAd) return;
    self.showing = NO;
    [self.bridge rewardedVideoAdDidClose:self];
}
//激励视频播放结束
- (void)rewardVideoPlayEnd:(OSETRewardVideoAd *)rewardVideoAd checkString:(NSString *)checkString {
    if (rewardVideoAd != self.rewardAd) return;
    [self.bridge rewardedVideoAd:self didPlayFinishWithError:nil];

}
//激励视频播放出错
- (void)rewardVideoPlayError:(id)rewardVideoAd error:(NSError *)error{
    if (rewardVideoAd != self.rewardAd) return;
    [self.bridge rewardedVideoAd:self didPlayFinishWithError:error];
}
//激励视频开始播放
- (void)rewardVideoPlayStart:(OSETRewardVideoAd *)rewardVideoAd checkString:(NSString *)checkString {
    if (rewardVideoAd != self.rewardAd) return;
    [self.bridge rewardedVideoAdDidVisible:self];

}
/** 按平台支持的接口转发验奖结果和奖励扩展。 */
- (void)rewardVideoOnReward:(OSETRewardVideoAd *)rewardVideoAd checkString:(NSString *)checkString {
    if (rewardVideoAd != self.rewardAd) return;
    if (!rewardVideoAd || rewardVideoAd != self.rewardAd) return;
    id<AWMCustomRewardedVideoAdapterBridge> bridge = self.bridge;
    NSMutableDictionary *extra = [NSMutableDictionary dictionaryWithDictionary:rewardVideoAd.rewardExtra ?: @{}];
    extra[@"reward_type"] = @(rewardVideoAd.rewardType);
    extra[@"verify"] = @(rewardVideoAd.verify);
    if (!rewardVideoAd.verify) {
        NSString *message = [extra[@"server_msg"] isKindOfClass:NSString.class] ? extra[@"server_msg"] : nil;
        NSMutableDictionary *userInfo = [extra mutableCopy];
        userInfo[NSLocalizedDescriptionKey] = message.length ? message : @"奖励校验失败";
        NSError *error = [NSError errorWithDomain:@"OSETToBidAdapter" code:-1 userInfo:userInfo];
        if ([(id<NSObject>)bridge respondsToSelector:@selector(rewardedVideoAd:didRewardFailWithError:)]) {
            [(id<OSETToBidRewardFailureBridge>)bridge rewardedVideoAd:self didRewardFailWithError:error];
        } else {
            // 保留旧平台的真实失败结果，宿主通过请求参数区分不同加载轮次。
            WindMillAdRequest *request = [[bridge adRequest] copy];
            [NSNotificationCenter.defaultCenter postNotificationName:OSETToBidRewardVerificationDidFailNotification
                                                             object:request userInfo:@{@"error": error}];
        }
        return;
    }
    WindMillRewardInfo *info = [[WindMillRewardInfo alloc] initWithIsCompeltedView:YES];
    info.userId = [extra[@"user_id"] isKindOfClass:NSString.class] ? extra[@"user_id"] : rewardVideoAd.userId;
    // 新版平台通过extraInfo承载渠道奖励字段，旧版没有此属性时保持可调用。
    if ([info respondsToSelector:@selector(setExtraInfo:)]) {
        [(id<OSETToBidRewardInfoMetadata>)info setExtraInfo:[extra copy]];
    }
    [bridge rewardedVideoAd:self didRewardSuccessWithInfo:info];
}

@end
