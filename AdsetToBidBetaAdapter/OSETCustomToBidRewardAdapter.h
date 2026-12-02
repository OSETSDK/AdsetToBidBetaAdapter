//
//  OSETCustomToBidRewardAdapter.h
//  YhsADSProject
//
//  Created by Shens on 9/7/2025.
//

#import <Foundation/Foundation.h>
#import <WindMillSDK/WindMillSDK.h>
NS_ASSUME_NONNULL_BEGIN

/**
 * 平台不支持验奖失败桥接时发送的失败通知。
 *
 * @note object为当前WindMillAdRequest的副本，保留placementId、userId及options，
 *       宿主应使用options中的自有请求标识匹配当前广告；userInfo[@"error"]为NSError。
 *       通知在奖励回调所在的线程发送，界面更新需切到主线程。
 */
FOUNDATION_EXPORT NSNotificationName const OSETToBidRewardVerificationDidFailNotification;

@interface OSETCustomToBidRewardAdapter : NSObject<AWMCustomRewardedVideoAdapter>

@end

NS_ASSUME_NONNULL_END
