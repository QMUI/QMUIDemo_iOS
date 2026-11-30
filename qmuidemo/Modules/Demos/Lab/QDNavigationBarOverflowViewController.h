//
//  QDNavigationBarOverflowViewController.h
//  qmuidemo
//
//  Created by MoLice on 2026/11/12.
//  Copyright © 2026 QMUI Team. All rights reserved.
//

#import "QDCommonGroupListViewController.h"

/// 演示 iOS 26 起导航栏空间不足时，放不下的 UIBarButtonItem 会被自动收纳进 "..."（overflow）按钮、
/// 点击 "..." 弹出系统 UIMenu 的行为，以及几种「感知收纳项 + 自定义点击」的方案。
@interface QDNavigationBarOverflowViewController : QDCommonGroupListViewController

@end
