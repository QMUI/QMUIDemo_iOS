//
//  QDTabBarDemoViewController.m
//  qmuidemo
//
//  Created by QMUI Team on 2016/10/9.
//  Copyright © 2016年 QMUI Team. All rights reserved.
//

#import "QDTabBarDemoViewController.h"

@interface QDTabBarDemoViewController ()

@property(nonatomic, strong) UITabBar *tabBar;
@property(nonatomic, strong) UIView *blurTestView;
@property(nonatomic, strong) UIView *blurTestView2;
@end

@implementation QDTabBarDemoViewController

- (void)initSubviews {
    [super initSubviews];
    
    // 双击 tabBarItem 的回调
    __weak __typeof(self)weakSelf = self;
    void (^tabBarItemDoubleTapBlock)(UITabBarItem *tabBarItem, NSInteger index) = ^(UITabBarItem *tabBarItem, NSInteger index) {
        [QMUITips showInfo:[NSString stringWithFormat:@"双击了第 %@ 个 tab", @(index + 1)] inView:weakSelf.view hideAfterDelay:1.2];
    };
    
    self.tabBar = [[UITabBar alloc] init];
    
    UITabBarItem *item1 = [QDUIHelper tabBarItemWithTitle:@"QMUIKit" image:[UIImageMake(@"icon_tabbar_uikit") imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] selectedImage:UIImageMake(@"icon_tabbar_uikit_selected") tag:0];
    item1.qmui_doubleTapBlock = tabBarItemDoubleTapBlock;
    
    UITabBarItem *item2 = [QDUIHelper tabBarItemWithTitle:@"Components" image:[UIImageMake(@"icon_tabbar_component") imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] selectedImage:UIImageMake(@"icon_tabbar_component_selected") tag:1];
    item2.qmui_doubleTapBlock = tabBarItemDoubleTapBlock;
    
    UITabBarItem *item3 = [QDUIHelper tabBarItemWithTitle:@"Lab" image:[UIImageMake(@"icon_tabbar_lab") imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] selectedImage:UIImageMake(@"icon_tabbar_lab_selected") tag:2];
    item3.qmui_doubleTapBlock = tabBarItemDoubleTapBlock;
    
    self.tabBar.items = @[item1, item2, item3];
    self.tabBar.selectedItem = item1;
    [self.tabBar sizeToFit];
    [self.view addSubview:self.tabBar];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat tabBarHeight = TabBarHeight;
    self.tabBar.frame = CGRectMake(0, CGRectGetHeight(self.view.bounds) - tabBarHeight, CGRectGetWidth(self.view.bounds), tabBarHeight);
    if (self.blurTestView) {
        CGRect rect = [self.tableView convertRect:self.tabBar.frame fromView:self.view];
        self.blurTestView.frame = CGRectMake(100, CGRectGetMinY(rect) - 25, CGRectGetWidth(self.tableView.bounds) - 100 * 2, 25 * 2);
    }
    if (self.blurTestView2) {
        self.blurTestView2.frame = CGRectMake(100, - 25, CGRectGetWidth(self.tableView.bounds) - 100 * 2, 25 * 2);
    }
}

- (void)initDataSource {
    self.dataSourceWithDetailText = [[QMUIOrderedDictionary alloc] initWithKeysAndObjects:
                                     @"双击 UITabBarItem 可触发双击事件", @"点击本 cell 可重新设置 title，触发 item 重新构造",
                                     @"可获取 UITabBarItem 上的 imageView", @"例如这里拿到 imageView 后会做动画",
                                     @"可精准指定 UITabBar 的磨砂和前景色", @"兼容所有 iOS 版本。而系统仅在 iOS 13 及以后才提供 backgroundEffect 的修改方式，且系统的 UIVisualEffectView 在展示一些 UIBlurEffectStyle 时会强制加一个前景色，导致业务再叠加的前景色效果不可控，因此 QMUI 提供接口可以屏蔽系统的前景色，只显示业务的，从而达到精准控制设计效果的作用。",
                                     @"磨砂前景支持垂直渐变", @"对应 qmui_effectForegroundGradientColors/Locations/StartPoint/EndPoint。渐变与纯色互斥，后设置的生效；切换 Dark Mode 时颜色会自动刷新；开启“降低透明度”后会变为不透明。",
                                     @"渐变置 nil 可回退到纯色", @"验证向后兼容：清除渐变后重新设置 qmui_effectForegroundColor，效果与只使用纯色的历史版本一致。",
                                     nil];
}

- (void)didSelectCellWithTitle:(NSString *)title {
    
    if ([title isEqualToString:@"双击 UITabBarItem 可触发双击事件"]) {
        // 修改 title 会导致 UITabBar 重新构造 view，要确保这种场景也能让 doubleTap 生效
        self.tabBar.items.firstObject.title = @"QMUIKit 2";
    } else if ([title isEqualToString:@"可获取 UITabBarItem 上的 imageView"]) {
        // 注意只有在 UITabBar 可见的时候才能获取到这个 view，如果一初始化 UITabBarItem 就立马获取，是获取不到的。
        UIImageView *imageViewInTabBarItem = self.tabBar.items.firstObject.qmui_imageView;
        if (imageViewInTabBarItem) {
            [UIView animateWithDuration:.25 delay:0 usingSpringWithDamping:.1 initialSpringVelocity:5 options:QMUIViewAnimationOptionsCurveOut animations:^{
                imageViewInTabBarItem.transform = CGAffineTransformMakeScale(1.4, 1.4);
            } completion:^(BOOL finished) {
                imageViewInTabBarItem.transform = CGAffineTransformIdentity;
            }];
        }
    } else if ([title isEqualToString:@"可精准指定 UITabBar 的磨砂和前景色"]) {
        
        // backgroundImage 优先级比 backgroundEffect 高，所以这里主动把 backgroundImage 清理掉
        self.tabBar.backgroundImage = nil;
        self.tabBar.barTintColor = nil;
        
        NSArray<NSNumber *> *effectStyles = @[
            @(UIBlurEffectStyleExtraLight),
            @(UIBlurEffectStyleLight),
            @(UIBlurEffectStyleDark),
            @(UIBlurEffectStyleProminent),
            @(UIBlurEffectStyleSystemUltraThinMaterialLight),
            @(UIBlurEffectStyleSystemMaterialLight),
            @(UIBlurEffectStyleSystemChromeMaterialLight),
            @(UIBlurEffectStyleSystemUltraThinMaterialDark),
            @(UIBlurEffectStyleSystemMaterialDark),
            @(UIBlurEffectStyleSystemChromeMaterialDark),
        ];

        UIBlurEffectStyle style = effectStyles[arc4random() % effectStyles.count].integerValue;
        UIBlurEffect *effect = [UIBlurEffect effectWithStyle:style];
        self.tabBar.qmui_effect = effect;
        self.tabBar.qmui_effectForegroundColor = [UIColor.qd_tintColor colorWithAlphaComponent:.3];
        
        // 为了展示磨砂效果，tabBar 背后垫一个 view 来查看透过磨砂的样子
        if (!self.blurTestView) {
            self.blurTestView = UIView.new;
            self.blurTestView.backgroundColor = UIColor.qd_tintColor;
            [self.tableView addSubview:self.blurTestView];
            [self.view setNeedsLayout];
        }
        
        UINavigationBar *navigationBar = self.navigationController.navigationBar;
        [navigationBar setBackgroundImage:nil forBarMetrics:UIBarMetricsDefault];
        navigationBar.barTintColor = nil;
        [navigationBar setNeedsLayout];
        [navigationBar layoutIfNeeded];
        navigationBar.qmui_effect = effect;
        navigationBar.qmui_effectForegroundColor = [UIColor.qd_tintColor colorWithAlphaComponent:.3];
        
        // 为了展示磨砂效果，tabBar 背后垫一个 view 来查看透过磨砂的样子
        if (!self.blurTestView2) {
            self.blurTestView2 = UIView.new;
            self.blurTestView2.backgroundColor = UIColor.qd_tintColor;
            [self.tableView addSubview:self.blurTestView2];
            [self.view setNeedsLayout];
        }
    } else if ([title isEqualToString:@"磨砂前景支持垂直渐变"]) {
        
        // backgroundImage、barTintColor 的优先级比磨砂高，先把它们清理掉
        self.tabBar.backgroundImage = nil;
        self.tabBar.barTintColor = nil;
        UINavigationBar *navigationBar = self.navigationController.navigationBar;
        [navigationBar setBackgroundImage:nil forBarMetrics:UIBarMetricsDefault];
        navigationBar.barTintColor = nil;
        [navigationBar setNeedsLayout];
        [navigationBar layoutIfNeeded];
        
        UIBlurEffect *effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleLight];
        
        // 这里是“垂直渐变”的完整用法，四个属性与 UIVisualEffectView(QMUI) 上的同名属性一一对应，bar 只负责透传。注意渐变与纯色互斥，设置渐变会清掉之前设置的 qmui_effectForegroundColor
        self.tabBar.qmui_effect = effect;
        self.tabBar.qmui_effectForegroundGradientColors = [self gradientColors];
        self.tabBar.qmui_effectForegroundGradientLocations = @[@0, @0.5, @1];
        self.tabBar.qmui_effectForegroundGradientStartPoint = CGPointMake(0.5, 0);
        self.tabBar.qmui_effectForegroundGradientEndPoint = CGPointMake(0.5, 1);
        
        navigationBar.qmui_effect = effect;
        navigationBar.qmui_effectForegroundGradientColors = [self gradientColors];
        navigationBar.qmui_effectForegroundGradientLocations = @[@0, @0.5, @1];
        navigationBar.qmui_effectForegroundGradientStartPoint = CGPointMake(0.5, 0);
        navigationBar.qmui_effectForegroundGradientEndPoint = CGPointMake(0.5, 1);
        
        if (!self.blurTestView) {
            self.blurTestView = UIView.new;
            self.blurTestView.backgroundColor = UIColor.qd_tintColor;
            [self.tableView addSubview:self.blurTestView];
            [self.view setNeedsLayout];
        }
        if (!self.blurTestView2) {
            self.blurTestView2 = UIView.new;
            self.blurTestView2.backgroundColor = UIColor.qd_tintColor;
            [self.tableView addSubview:self.blurTestView2];
            [self.view setNeedsLayout];
        }
    } else if ([title isEqualToString:@"渐变置 nil 可回退到纯色"]) {
        
        // 清除渐变后重新设置纯色，效果应该与改造前只使用 qmui_effectForegroundColor 的表现一致
        self.tabBar.qmui_effectForegroundGradientColors = nil;
        self.tabBar.qmui_effectForegroundGradientLocations = nil;
        self.tabBar.qmui_effectForegroundColor = [UIColor.qd_tintColor colorWithAlphaComponent:.3];
        
        UINavigationBar *navigationBar = self.navigationController.navigationBar;
        navigationBar.qmui_effectForegroundGradientColors = nil;
        navigationBar.qmui_effectForegroundGradientLocations = nil;
        navigationBar.qmui_effectForegroundColor = [UIColor.qd_tintColor colorWithAlphaComponent:.3];
    }
    
    [self.tableView qmui_clearSelection];
}

/// 界面色 + 主题色，切换 Dark Mode 时由 QMUITheme 重新解析，用于验证渐变颜色能否跟随主题刷新。各段颜色记得带透明度，否则看不到背后的磨砂
- (NSArray<UIColor *> *)gradientColors {
    return @[[UIColor.qd_backgroundColor colorWithAlphaComponent:.9],
             [UIColor.qd_tintColor colorWithAlphaComponent:.2],
             [UIColor.qd_tintColor colorWithAlphaComponent:.6]];
}

@end
