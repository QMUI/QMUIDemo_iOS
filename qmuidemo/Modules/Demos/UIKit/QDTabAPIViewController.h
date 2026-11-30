//
//  QDTabAPIViewController.h
//  qmuidemo
//
//  Created by molice on 2026/11/5.
//  Copyright © 2026 QMUI Team. All rights reserved.
//

#import "QDCommonViewController.h"

NS_ASSUME_NONNULL_BEGIN

/**
 对比 iOS 18 新增的 UITab / UITabGroup 与传统 UITabBarController.viewControllers + UITabBarItem 的差异。

 页面内嵌一个真实的 UITabBarController 作为 childViewController，顶部分段控件可在三种搭建方式之间切换：
 1. 传统写法：viewControllers + UITabBarItem；
 2. UITab 写法：tabs，内容与写法 1 完全等价，用于逐像素对比；
 3. UITabGroup + UISearchTab：带分组与搜索 tab，iPad 上还会展示 sidebar。

 底部实时打印当前的 viewControllers.count / tabs.count / tabBar.items 等运行时状态，
 用于确认「UITab 只是替换了数据源，UITabBar 仍然是那个渲染层」这一点。
 */
@interface QDTabAPIViewController : QDCommonViewController

@end

NS_ASSUME_NONNULL_END
