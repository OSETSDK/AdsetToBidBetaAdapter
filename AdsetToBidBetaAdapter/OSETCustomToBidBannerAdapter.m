#import <objc/runtime.h>
//
//  OSETCustomToBidBannerAdapter.m
//  YhsADSProject
//
//  Created by Shens on 9/7/2025.
//

#import "OSETCustomToBidBannerAdapter.h"

#import <WindFoundation/WindFoundation.h>
#import <Adset/OSETSDK.h>
#import "OSETToBidBiddingHelper.h"

// Banner 加载成功只返回视图，使用每轮代理绑定请求，避免旧视图污染新轮次。
@interface OSETToBidBannerDelegateProxy : NSProxy
@property (nonatomic, weak) id target;
@property (nonatomic, copy) BOOL (^isCurrent)(void);
@end
@implementation OSETToBidBannerDelegateProxy
- (BOOL)respondsToSelector:(SEL)selector { return self.isCurrent() && [self.target respondsToSelector:selector]; }
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    NSMethodSignature *signature = [self.target methodSignatureForSelector:selector];
    if (signature) return signature;
    struct objc_method_description method = protocol_getMethodDescription(@protocol(OSETBannerAdDelegate), selector, NO, YES);
    return method.types ? [NSMethodSignature signatureWithObjCTypes:method.types] : nil;
}
- (void)forwardInvocation:(NSInvocation *)invocation {
    id target = self.target;
    if (self.isCurrent() && [target respondsToSelector:invocation.selector]) [invocation invokeWithTarget:target];
}
@end

@interface  OSETCustomToBidBannerAdapter()<OSETBannerAdDelegate>
@property (nonatomic, strong) OSETToBidBannerDelegateProxy *requestDelegate;
@property (nonatomic, weak) id<AWMCustomBannerAdapterBridge> bridge;
@property (atomic,strong) OSETBannerAd *bannerAd;
@property (atomic,strong)OSETBaseView * view;
@property (nonatomic, assign) BOOL isReady;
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
    self.isReady = NO;
    self.view = nil;
    NSString *sizeStr = [parameter.customInfo objectForKey:@"adSize"];
    CGSize adSize = CGSizeFromString(sizeStr);
    UIViewController *viewController = [self.bridge viewControllerForPresentingModalView];
    if (CGSizeEqualToSize(CGSizeZero, adSize)) {
        adSize = CGSizeMake(viewController.view.frame.size.width, 80);
    }else{
        if(adSize.width > viewController.view.frame.size.width){
            adSize.width = viewController.view.frame.size.width;
        }
        if(adSize.width < 100){
            adSize.width = 100;
        }
        if(adSize.height < 80){
            adSize.height = 80;
        }
    }
    NSString *osetSlotId = parameter.placementId;
    self.bannerAd.delegate = nil;
    self.bannerAd = [[OSETBannerAd alloc]initWithSlotId:osetSlotId  rootViewController:viewController rect:CGRectMake(0, 0, adSize.width, adSize.height)];
    __weak typeof(self) weakSelf = self;
    __weak OSETBannerAd *request = self.bannerAd;
    OSETToBidBannerDelegateProxy *proxy = [OSETToBidBannerDelegateProxy alloc];
    proxy.target = self;
    proxy.isCurrent = ^BOOL { return request && weakSelf.bannerAd == request; };
    self.requestDelegate = proxy;
    self.bannerAd.delegate = (id<OSETBannerAdDelegate>)proxy;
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
