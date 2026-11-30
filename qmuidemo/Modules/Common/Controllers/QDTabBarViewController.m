//
//  QDTabBarViewController.m
//  qmuidemo
//
//  Created by QMUI Team on 15/6/2.
//  Copyright (c) 2015年 QMUI Team. All rights reserved.
//

#import "QDTabBarViewController.h"

/// 系统竖栏许可私有 trait（iOS 27.1+）：1 允许、2 禁用。类不存在时返回 Nil，调用方不做任何写入，交回系统默认行为。
/// 私有 API，系统升级时须回归。
static Class QDSystemVerticalBarAllowedTrait(void) {
    if (@available(iOS 27.1, *)) {
        static Class clazz = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            // _UITraitSystemVerticalBarAllowed
            clazz = NSClassFromString([NSString qmui_stringByConcat:@"_", @"UITrait", @"SystemVerticalBar", @"Allowed", nil]);
        });
        return clazz;
    }
    return Nil;
}

@interface QDTabBarViewController ()

@end

@implementation QDTabBarViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    [self qd_updateVerticalBarAllowedTraits];
}

- (void)setViewControllers:(NSArray<__kindof UIViewController *> *)viewControllers animated:(BOOL)animated {
    [super setViewControllers:viewControllers animated:animated];
    [self qd_updateVerticalBarAllowedTraits];
}

#pragma mark - iPhone Duo 纵向栏

// 目标：TabBar 保持在底部横排，导航栏按钮仍进入侧边竖栏（右上角）。
// - TabBarController 自身禁用竖栏（2），它管理的 UITabBar 回到底部；
// - 各个子 vc（导航控制器）重新允许竖栏（1），trait 向下传递时覆盖掉父级的 2，导航栏按钮继续走竖栏。
- (void)qd_updateVerticalBarAllowedTraits {
    if (@available(iOS 27.1, *)) {
        Class trait = QDSystemVerticalBarAllowedTrait();
        if (!trait) return;
        [self qd_setVerticalBarAllowed:2 trait:trait forViewController:self];
        for (UIViewController *child in self.viewControllers) {
            [self qd_setVerticalBarAllowed:1 trait:trait forViewController:child];
        }
    }
}

- (void)qd_setVerticalBarAllowed:(NSInteger)value trait:(Class)trait forViewController:(UIViewController *)viewController API_AVAILABLE(ios(27.1)) {
    id<UITraitOverrides> overrides = viewController.traitOverrides;
    // 只在取值变化时写入并刷新配置，避免刷新竖栏配置引发的重复布局
    if ([overrides containsTrait:trait] && [overrides valueForNSIntegerTrait:trait] == value) {
        return;
    }
    [overrides setNSIntegerValue:value forTrait:trait];
    [viewController setNeedsUpdateOfVerticalBarConfiguration];
}

@end
