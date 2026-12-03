//
//  OSETCustomToBidBannerAdapter.m
//  YhsADSProject
//
//  Created by Shens on 9/7/2025.
//

#import "OSETCustomToBidBannerAdapter.h"

#import <WindFoundation/WindFoundation.h>
#if __has_include(<OSETSDK/OSETSDK.h>)
#import <OSETSDK/OSETSDK.h>
#else
#import <Adset/OSETSDK.h>
#endif
#import "OSETToBidBiddingHelper.h"

@class OSETToBidBannerRequestDelegate;

@interface  OSETCustomToBidBannerAdapter()<OSETBannerAdDelegate>
@property (nonatomic, strong) OSETToBidBannerRequestDelegate *requestDelegate;
@property (nonatomic, weak) id<AWMCustomBannerAdapterBridge> bridge;
@property (atomic,strong) OSETBannerAd *bannerAd;
@property (atomic,strong)OSETBaseView * view;
@property (nonatomic, assign) BOOL isReady;
@end

/** 每轮Banner的回调接收器；请求失效后不再向适配器交付回调。 */
@interface OSETToBidBannerRequestDelegate : NSObject <OSETBannerAdDelegate>
/// 本轮请求所属适配器。
@property (nonatomic, weak) OSETCustomToBidBannerAdapter *owner;
/// 本轮SDK广告入口，用于区分迟到回调。
@property (nonatomic, weak) OSETBannerAd *request;
@end
@implementation OSETToBidBannerRequestDelegate
- (id<OSETBannerAdDelegate>)currentTarget {
    OSETCustomToBidBannerAdapter *owner=self.owner;
    OSETBannerAd *request=self.request;
    return request && owner.bannerAd==request ? owner : nil;
}
- (BOOL)respondsToSelector:(SEL)selector {
    if (selector==@selector(bannerDidReceiveSuccess:slotId:) || selector==@selector(bannerLoadToFailed:error:) ||
        selector==@selector(bannerDidClick:) || selector==@selector(bannerDidClose:) || selector==@selector(bannerDidExposures:)) {
        return [[self currentTarget] respondsToSelector:selector];
    }
    return [super respondsToSelector:selector];
}
- (void)bannerDidReceiveSuccess:(id)banner slotId:(NSString *)slotId {
    id<OSETBannerAdDelegate> target=[self currentTarget];
    if ([target respondsToSelector:_cmd]) [target bannerDidReceiveSuccess:banner slotId:slotId];
}
- (void)bannerLoadToFailed:(id)banner error:(NSError *)error {
    id<OSETBannerAdDelegate> target=[self currentTarget];
    if ([target respondsToSelector:_cmd]) [target bannerLoadToFailed:banner error:error];
}
- (void)bannerDidClick:(id)banner {
    id<OSETBannerAdDelegate> target=[self currentTarget];
    if ([target respondsToSelector:_cmd]) [target bannerDidClick:banner];
}
- (void)bannerDidClose:(id)banner {
    id<OSETBannerAdDelegate> target=[self currentTarget];
    if ([target respondsToSelector:_cmd]) [target bannerDidClose:banner];
}
- (void)bannerDidExposures:(id)banner {
    id<OSETBannerAdDelegate> target=[self currentTarget];
    if ([target respondsToSelector:_cmd]) [target bannerDidExposures:banner];
}
@end


@implementation OSETCustomToBidBannerAdapter
- (instancetype)initWithBridge:(id<AWMCustomBannerAdapterBridge>)bridge {
    self = [super init];
    if (self) {
        _bridge = bridge;
    }
    return self;
}
- (void)loadAdWithPlacementId:(NSString *)placementId parameter:(AWMParameter *)parameter {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self loadAdWithPlacementId:placementId parameter:parameter]; });
        return;
    }
    self.isReady = NO;
    self.view = nil;
    self.bannerAd.delegate = nil;
    self.bannerAd = nil;
    self.requestDelegate = nil;
    UIViewController *viewController = [self.bridge viewControllerForPresentingModalView];
    CGFloat hostWidth = CGRectGetWidth(viewController.view.bounds);
    if (!viewController || !isfinite(hostWidth) || hostWidth <= 0) {
        NSError *error = [NSError errorWithDomain:@"OSETToBidBannerAdapter" code:72002
                                        userInfo:@{NSLocalizedDescriptionKey: @"Banner 缺少可用的展示容器"}];
        [self.bridge bannerAd:self didLoadFailWithError:error ext:nil];
        return;
    }
    id customInfo = parameter.customInfo;
    id sizeString = [customInfo isKindOfClass:NSDictionary.class] ? customInfo[@"adSize"] : nil;
    CGSize adSize = [sizeString isKindOfClass:NSString.class] ? CGSizeFromString(sizeString) : CGSizeZero;
    adSize.width = isfinite(adSize.width) && adSize.width > 0 ? MIN(hostWidth, MAX(100, adSize.width)) : hostWidth;
    adSize.height = isfinite(adSize.height) && adSize.height > 0 ? MAX(80, adSize.height) : 80;
    NSString *osetSlotId = parameter.placementId;
    self.bannerAd = [[OSETBannerAd alloc]initWithSlotId:osetSlotId  rootViewController:viewController rect:CGRectMake(0, 0, adSize.width, adSize.height)];
    OSETToBidBannerRequestDelegate *delegate=[[OSETToBidBannerRequestDelegate alloc] init];
    delegate.owner=self;
    delegate.request=self.bannerAd;
    self.requestDelegate=delegate;
    self.bannerAd.delegate=delegate;
    [self.bannerAd loadAdData];
}
- (BOOL)mediatedAdStatus {
    return self.isReady;
}
- (void)didReceiveBidResult:(AWMMediaBidResult *)result {
    OSETToBidReportBidResult(self.view, result);
}
- (void)destory {
    self.isReady = NO;
    self.bannerAd.delegate = nil;
    self.bannerAd = nil;
    self.view = nil;
}

- (void)bannerDidReceiveSuccess:(id)bannerView slotId:(NSString *)slotId{
    if (![bannerView isKindOfClass:[OSETBaseView class]]) {
        return;
    }
    OSETBaseView * view = bannerView;
    if([bannerView isKindOfClass:[UIView class]]){
        view.frame = CGRectMake(0,0, view.frame.size.width,view.frame.size.height);
    }
    // bridge 可能同步触发竞价结果，必须先保存绑定当前请求的 View。
    self.view = view;
    NSString *price = [NSString stringWithFormat:@"%ld",(long)view.eCPM];
    [self.bridge bannerAd:self didAdServerResponse:view ext:@{
        WindMillConstant.ECPM : price
    }];
    if (self.view != view) {
        return;
    }
    self.isReady = YES;
    [self.bridge bannerAd:self didLoad:view];
}
/// banner加载失败
- (void)bannerLoadToFailed:(id)bannerView error:(NSError *)error{
    self.isReady = NO;
    [self.bridge bannerAd:self didLoadFailWithError:error ext:nil];
}
-(void)bannerDidClick:(id)bannerView{
    [self.bridge bannerAdDidClick:self bannerView:bannerView];

}
-(void)bannerDidClose:(id)bannerView{
    [self.bridge bannerAdDidClosed:self bannerView:bannerView];

}
- (void)bannerDidExposures:(id)banner{
    [self.bridge bannerAdDidBecomeVisible:self bannerView:banner];
}

@end
