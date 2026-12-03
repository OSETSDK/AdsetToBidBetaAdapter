//
//  OSETCustomToBidInterstitialAdapter.m
//  YhsADSProject
//
//  Created by Shens on 9/7/2025.
//

#import "OSETCustomToBidInterstitialAdapter.h"

#import <WindFoundation/WindFoundation.h>
#if __has_include(<OSETSDK/OSETSDK.h>)
#import <OSETSDK/OSETSDK.h>
#else
#import <Adset/OSETSDK.h>
#endif
#import "OSETToBidBiddingHelper.h"

@interface OSETCustomToBidInterstitialAdapter ()<OSETInterstitialAdDelegate>
@property (nonatomic, weak) id<AWMCustomInterstitialAdapterBridge> bridge;
@property (atomic, strong) OSETInterstitialAd *interstitialAd;
@property (nonatomic, strong) AWMParameter *parameter;
@property (nonatomic, assign) BOOL isReady;
@property (nonatomic, assign) BOOL showing;
@end

@implementation OSETCustomToBidInterstitialAdapter
- (instancetype)initWithBridge:(id<AWMCustomInterstitialAdapterBridge>)bridge {
    self = [super init];
    if (self) {
        _bridge = bridge;
    }
    return self;
}
- (BOOL)mediatedAdStatus {
    if(self.interstitialAd && self.interstitialAd.isAdValid){
        return self.interstitialAd.isAdValid;
    }
    return NO;
}

- (void)didReceiveBidResult:(AWMMediaBidResult *)result {
    OSETToBidReportBidResult(self.interstitialAd, result);
}
- (void)destory {
    [self removeInterstitialAd];
}
- (void)removeInterstitialAd {
    self.showing = NO;
    self.interstitialAd.delegate = nil;
    self.interstitialAd = nil;
}
- (void)loadAdWithPlacementId:(NSString *)placementId parameter:(AWMParameter *)parameter {
    self.parameter = parameter;
    self.showing = NO;
    NSString *osetSlotId = parameter.placementId;
    self.interstitialAd.delegate = nil;
    self.interstitialAd = [[OSETInterstitialAd alloc] initWithSlotId:osetSlotId];
    self.interstitialAd.delegate = self;
    [self.interstitialAd loadInterstitialAdData];
}
/// 展示广告的方法
/// @param viewController 控制器对象
/// @param parameter 展示广告的参数，由ToBid接入媒体配置
- (void)showAdFromRootViewController:(UIViewController *)viewController parameter:(AWMParameter *)parameter{
    if(!self.showing && self.interstitialAd.isAdValid && viewController){
        self.showing = YES;
        [self.interstitialAd showInterstitialFromRootViewController:viewController];
    } else {
        NSError *error = [NSError errorWithDomain:@"OSETToBidAdapter" code:200014
            userInfo:@{NSLocalizedDescriptionKey: @"广告未就绪或已失效"}];
        if (!viewController) error = [NSError errorWithDomain:@"OSETToBidAdapter" code:200006
            userInfo:@{NSLocalizedDescriptionKey: @"展示控制器为空"}];
        [self.bridge interstitialAdDidShowFailed:self error:error];
    }
}
- (void)interstitialDidReceiveSuccess:(nonnull id)interstitialAd slotId:(nonnull NSString *)slotId {
    if (interstitialAd != self.interstitialAd) return;
    NSString *price = [NSString stringWithFormat:@"%ld",(long)self.interstitialAd.eCPM];
    [self.bridge interstitialAd:self didAdServerResponseWithExt:@{
        WindMillConstant.ECPM : price
    }];
    if (interstitialAd != self.interstitialAd) return;
    [self.bridge interstitialAdDidLoad:self];
}

- (void)interstitialLoadToFailed:(nonnull id)interstitialAd error:(nonnull NSError *)error {
    if (interstitialAd != self.interstitialAd) return;
    if (self.showing) {
        [self.bridge interstitialAdDidShowFailed:self error:error];
    } else {
        [self.bridge interstitialAd:self didLoadFailWithError:error ext:@{}];
    }
}

- (void)interstitialDidClick:(nonnull id)interstitialAd {
    if (interstitialAd != self.interstitialAd) return;
    [self.bridge interstitialAdDidClick:self];
}

- (void)interstitialDidClose:(nonnull id)interstitialAd {
    if (interstitialAd != self.interstitialAd) return;
    self.showing = NO;
    [self.bridge interstitialAdDidClose:self];
}
- (void)interstitialExposured:(id)interstitialAd{
    if (interstitialAd != self.interstitialAd) return;
    [self.bridge interstitialAdDidVisible:self];
}
@end
