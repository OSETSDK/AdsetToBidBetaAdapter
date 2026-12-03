#ifndef OSETToBidBiddingHelper_h
#define OSETToBidBiddingHelper_h

#if __has_include(<OSETSDK/OSETSDK.h>)
#import <OSETSDK/OSETSDK.h>
#else
#import <Adset/OSETSDK.h>
#endif
#import <WindMillSDK/WindMillSDK.h>
#import <dispatch/dispatch.h>
#import <math.h>

static inline UIWindow *OSETToBidForegroundWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        UIWindow *visibleWindow = nil;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.rootViewController) continue;
            if (window.isKeyWindow) return window;
            if (!window.hidden && !visibleWindow) visibleWindow = window;
        }
        if (visibleWindow) return visibleWindow;
    }
    return nil;
}

// ToBid 与 OSET 的失败原因编码不同，不能直接透传枚举值。
static inline OSETBiddingFailureReason OSETToBidLossReason(TBReason reason) {
    switch (reason) {
        case TBReasonTimeout:
            return OSETBiddingFailureReasonTimeout;
        case TBReasonAboveBottomPrice:
            return OSETBiddingFailureReasonBelowFloorPrice;
        case TBReasonBidFailed:
            return OSETBiddingFailureReasonLowBid;
        case TBReasonCacheExpired:
            return OSETBiddingFailureReasonExpired;
        case TBReasonNone:
        case TBReasonNoFill:
        case TBReasonBlockMaterial:
        case TBReasonBlockFrequencyControl:
        case TBReasonBlockCompetingProducts:
        case TBReasonOther:
        case TBReasonCustom:
        default:
            return OSETBiddingFailureReasonOther;
    }
}

// 平台提供的竞败首位报价就是二价；缺失、非法或负数统一按0传入SDK。
static inline NSNumber *OSETToBidProtocolPrice(id text) {
    if (![text isKindOfClass:NSString.class]) return nil;
    NSScanner *scanner = [NSScanner scannerWithString:text];
    double price = 0;
    return [scanner scanDouble:&price] && scanner.isAtEnd && isfinite(price) && price >= 0 ? @(price) : nil;
}

// 仅由下面的安全入口调用。只读取上报所需字段，不透传 ext / 推荐模型。
static inline NSDictionary *OSETToBidBiddingInfo(AWMMediaBidResult *result, BOOL isWin) {
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    NSMutableDictionary *extra = [NSMutableDictionary dictionaryWithDictionary:@{
        @"mediation": @"ToBid",
        @"win": @(isWin)
    }];
    if (isWin) {
        info[@"secondPrice"] = OSETToBidProtocolPrice(result.bidResult.lossEcpm) ?: @0;
        if ([result respondsToSelector:@selector(winnerPrice)]) {
            int64_t price = result.winnerPrice;
            if (price > 0) {
                info[OSETBiddingInfoBiddingPriceKey] = @(price);
            }
        }
    } else {
        OSETBiddingFailureReason lossReason = OSETBiddingFailureReasonOther;
        if ([result respondsToSelector:@selector(bidResult)]) {
            id model = result.bidResult;
            if ([model isKindOfClass:[TBBidResultModel class]] &&
                [model respondsToSelector:@selector(reason)]) {
                TBReason reason = [(TBBidResultModel *)model reason];
                lossReason = OSETToBidLossReason(reason);
                extra[@"reason"] = @(reason);
                info[@"rawLossReason"] = @(reason);
                NSNumber *price = OSETToBidProtocolPrice([(TBBidResultModel *)model winEcpm]);
                if (price) {
                    info[OSETBiddingInfoWinPriceKey] = price;
                    info[OSETBiddingInfoBiddingPriceKey] = price;
                }
            }
        }
        info[OSETBiddingInfoLossReasonKey] = @(lossReason);
    }
    info[OSETBiddingInfoExtraKey] = [extra copy];
    return [info copy];
}

// 每次有效回调都转交 SDK；去重由 OSETSDK 内部处理。
// 异常时放弃本次上报，避免上报影响广告主流程。
static inline void OSETToBidReportBidResult(id ad, AWMMediaBidResult *result) {
    @try {
        if (![result isKindOfClass:[AWMMediaBidResult class]] ||
            ![result respondsToSelector:@selector(win)]) {
            return;
        }
        if (![ad isKindOfClass:[OSETBaseAd class]] &&
            ![ad isKindOfClass:[OSETBaseView class]]) {
            return;
        }
        // View / SDK 对象统一在主线程使用，避免后台回调直接访问它们。
        // block 强引用当前广告实例，不会在执行时改用下一次加载的新对象。
        if (![NSThread isMainThread]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                OSETToBidReportBidResult(ad, result);
            });
            return;
        }
        BOOL isWin = result.win;
        SEL selector = isWin ? @selector(reportBiddingWinWithInfo:)
                             : @selector(reportBiddingLossWithInfo:);
        if (![ad respondsToSelector:selector]) {
            return;
        }
        NSDictionary *info = OSETToBidBiddingInfo(result, isWin);
        if (isWin) {
            [ad reportBiddingWinWithInfo:info];
        } else {
            [ad reportBiddingLossWithInfo:info];
        }
    } @catch (NSException *exception) {
        // 不在异常路径格式化未知对象或再次调用 SDK 日志。
        (void)exception;
    }
}

#endif
