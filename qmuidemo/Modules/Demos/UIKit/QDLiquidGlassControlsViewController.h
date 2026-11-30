//
//  QDLiquidGlassControlsViewController.h
//  qmuidemo
//
//  Created by molice on 2026/11/5.
//  Copyright © 2026 QMUI Team. All rights reserved.
//

#import "QDCommonViewController.h"

NS_ASSUME_NONNULL_BEGIN

/**
 把 iOS 26 液态玻璃下被重新设计过的几个系统控件集中到同一屏，便于横向对比它们的外观表现。

 玻璃材质的观感高度依赖「背后是什么内容」，所以这里的结构是：
 1. 背景是一个可滚动的内容层，支持切换照片 / 密集文字 / 彩色网格 / 纯白 / 纯黑；
 2. 被测控件固定浮在背景之上，不随背景滚动。

 这样滚动背景就能实时观察玻璃的折射变化，以及前景内容在各种背景上的可读性。
 背景切换与明暗切换都在导航栏右上角的菜单里。
 */
@interface QDLiquidGlassControlsViewController : QDCommonViewController

@end

NS_ASSUME_NONNULL_END
