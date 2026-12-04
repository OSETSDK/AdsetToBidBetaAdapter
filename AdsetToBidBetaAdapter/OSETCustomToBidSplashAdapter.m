//
//  OSETCustomToBidSplashAdapter.m
//  YhsADSProject
//
//  Created by Shens on 9/7/2025.
//

#import "OSETCustomToBidSplashAdapter.h"

#import <WindFoundation/WindFoundation.h>
#import <OSETSDK/OSETSDK.h>
#import "OSETToBidBiddingHelper.h"

@interface OSETCustomToBidSplashAdapter ()<OSETSplashAdDelegate>
@property (nonatomic, weak) id<AWMCustomSplashAdapterBridge> bridge;
@property (atomic, strong) OSETSplashAd *splashAd;
@property (nonatomic, assign) BOOL isReady;
@end

@implementation OSETCustomToBidSplashAdapter
- (instancetype)initWithBridge:(id<AWMCustomSplashAdapterBridge>)bridge {
    self = [super init];
    if (self) {
        _bridge = bridge;
    }
    return self;
}
- (BOOL)mediatedAdStatus {
    return self.isReady && self.splashAd.isAdValid;
}
- (void)loadAdWithPlacementId:(NSString *)placementId parameter:(AWMParameter *)parameter {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self loadAdWithPlacementId:placementId parameter:parameter]; });
        return;
    }
    self.isReady = NO;
    NSString *slotId = parameter.placementId;
    UIWindow *loadWindow = [self.bridge viewControllerForPresentingModalView].view.window ?: OSETToBidForegroundWindow();
    id extra = parameter.extra;
    id bottomView = [extra isKindOfClass:NSDictionary.class] ? extra[WindMillConstant.BottomView] : nil;
    self.splashAd.delegate = nil;
    self.splashAd = [[OSETSplashAd alloc] initWithSlotId:slotId window:loadWindow bottomView:[bottomView isKindOfClass:UIView.class] ? bottomView : nil];
    self.splashAd.delegate = self;
    [self.splashAd loadSplashAd];
}
- (void)showSplashAdInWindow:(UIWindow *)window parameter:(AWMParameter *)parameter {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self showSplashAdInWindow:window parameter:parameter]; });
        return;
    }
    UIWindow *targetWindow = window ?: [self.bridge viewControllerForPresentingModalView].view.window ?: OSETToBidForegroundWindow();
    BOOL ready = self.mediatedAdStatus;
    if (!ready || !targetWindow.rootViewController) {
        NSString *message = !ready ? @"开屏广告未就绪或已失效" : @"开屏展示窗口不可用";
        NSError *error = [NSError errorWithDomain:@"OSETToBidAdapter" code:70002
                                         userInfo:@{NSLocalizedDescriptionKey: message}];
        [self.bridge splashAdDidShowFailed:self error:error];
        return;
    }
    id extra = parameter.extra;
    id bottomView = [extra isKindOfClass:NSDictionary.class] ? extra[WindMillConstant.BottomView] : nil;
    [self.splashAd showSplashAdWithWindow:targetWindow bottomView:[bottomView isKindOfClass:UIView.class] ? bottomView : nil];
}
- (void)didReceiveBidResult:(AWMMediaBidResult *)result {
    OSETToBidReportBidResult(self.splashAd, result);
}
- (void)destory {
    [self removeSplashAdView];
}
- (void)removeSplashAdView {
    self.isReady = NO;
    self.splashAd.delegate = nil;
    self.splashAd = nil;
}
#pragma mark - OSETSplashAdDelegate

- (void)splashDidReceiveSuccess:(id)splashAd slotId:(NSString *)slotId{
    if (splashAd != self.splashAd) return;
    NSString *price = [NSString stringWithFormat:@"%ld",(long)self.splashAd.eCPM];
    [self.bridge splashAd:self didAdServerResponseWithExt:@{
        WindMillConstant.ECPM : price
    }];
    if (splashAd != self.splashAd) return;
    self.isReady = YES;
    [self.bridge splashAdDidLoad:self];
}

- (void)splashLoadToFailed:(id)splashAd error:(NSError *)error{
    if (splashAd != self.splashAd) return;
    self.isReady = NO;
    [self.bridge splashAd:self didLoadFailWithError:error ext:nil];
//    self.splashAd.delegate = nil;
//    self.splashAd = nil;
}

- (void)splashDidClick:(id)splashAd{
    if (splashAd != self.splashAd) return;
//    NSLog(@"OSETSDK click");
    [self.bridge splashAdDidClick:self];
}

- (void)splashDidClose:(id)splashAd{
    if (splashAd != self.splashAd) return;
    self.isReady = NO;
//    NSLog(@"OSETSDK close");
    self.splashAd.delegate = nil;
    self.splashAd = nil;
    [self.bridge splashAdDidClose:self];

}
- (void)splashAdExposured:(id)splashAd{
    if (splashAd != self.splashAd) return;
    [self.bridge splashAdWillVisible:self];
}
- (void)splashAdExposuredToFailed:(id)splashAd error:(NSError *)error {
    if (splashAd != self.splashAd) return;
    self.isReady = NO;
    [self.bridge splashAdDidShowFailed:self error:error];
}
- (void)splashWillClose:(id)splashAd{
    if (splashAd != self.splashAd) return;
}

- (void)dealloc {
}

@end
