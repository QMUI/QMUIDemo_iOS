//
//  QDLabViewController.m
//  qmui
//
//  Created by QMUI Team on 14/11/5.
//  Copyright (c) 2014年 QMUI Team. All rights reserved.
//

#import "QDLabViewController.h"
#import "QDCommonListViewController.h"
#import "QDAllSystemFontsViewController.h"
#import "QDFontPointSizeAndLineHeightViewController.h"
#import "QDAboutViewController.h"
#import "QDInteractiveDebugViewController.h"
#import "QDAllAnimationViewController.h"
#import "QDCAShapeLoadingViewController.h"
#import "QDReplicatorLayerViewController.h"
#import "QDRippleAnimationViewController.h"
#import "QDNavigationBarSmoothEffectViewController.h"
#import "QDNavigationBottomAccessoryViewController.h"
#import "QDNavigationBarOverflowViewController.h"
#import "QDBackBarButtonViewController.h"
#import "QDDropdownNotificationViewController.h"
#import "QDAnimationCurvesViewController.h"
#import "QDAttributedStringViewController.h"
#import "QDLiquidGlassControlsViewController.h"
#import "QDMenuViewController.h"
#import "QDTabAPIViewController.h"

@interface QDLabViewController ()

/// 第二个 section 的数据源，用于临时放置正在调试验证的入口
@property(nonatomic, copy) NSArray<NSString *> *debugDataSource;
@end

@implementation QDLabViewController

- (void)initDataSource {
    [super initDataSource];
    self.dataSource = @[@"All System Fonts",
                        @"Font & LineHeight",
                        @"NSAttributedString",
                        @"Animation",
                        @"Log Manager",
                        @"Interactive Debugger",
                        @"UINavigationBar Smooth Effect",
                        @"UINavigationBar Bottom Accessory",
                        @"Custom BackBarButtonItem",
                        @"Dropdown Notification",
                        ];
    self.debugDataSource = @[@"Liquid Glass Controls",
                             @"UIMenu",
                             @"UITab vs UITabBarItem",
                             @"UINavigationBar Overflow Items",
                             ];
}

- (NSString *)titleAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSString *> *dataSource = indexPath.section == 0 ? self.dataSource : self.debugDataSource;
    return dataSource[indexPath.row];
}

#pragma mark - <QMUITableViewDataSource, QMUITableViewDelegate>

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? self.dataSource.count : self.debugDataSource.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"调试验证" : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString * const identifier = @"normal";
    QMUITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[QMUITableViewCell alloc] initForTableView:tableView withStyle:UITableViewCellStyleValue1 reuseIdentifier:identifier];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    cell.textLabel.text = [self titleAtIndexPath:indexPath];
    cell.textLabel.font = UIFontMake(15);
    [cell updateCellAppearanceWithIndexPath:indexPath];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *title = [self titleAtIndexPath:indexPath];
    if (self.didSelectTitleBlock) {
        self.didSelectTitleBlock(title);
    }
    [self didSelectCellWithTitle:title];
}

#pragma mark - Event

- (void)didSelectCellWithTitle:(NSString *)title {
    __weak __typeof(self)weakSelf = self;
    UIViewController *viewController = nil;
    if ([title isEqualToString:@"All System Fonts"]) {
        viewController = [[QDAllSystemFontsViewController alloc] init];
    } else if ([title isEqualToString:@"Font & LineHeight"]) {
        viewController = [[QDFontPointSizeAndLineHeightViewController alloc] init];
    } else if ([title isEqualToString:@"NSAttributedString"]) {
        viewController = [[QDAttributedStringViewController alloc] init];
    } else if ([title isEqualToString:@"Animation"]) {
        viewController = ({
            QDCommonListViewController *vc = QDCommonListViewController.new;
            vc.dataSource = @[
                @"Animation Curves",
                @"Loading",
                @"Loading With CAShapeLayer",
                @"Animation For CAReplicatorLayer",
                @"水波纹"
            ];
            vc.didSelectTitleBlock = ^(NSString *title) {
                UIViewController *viewController = nil;
                if ([title isEqualToString:@"Loading"]) {
                    viewController = [[QDAllAnimationViewController alloc] init];
                }
                else if ([title isEqualToString:@"Loading With CAShapeLayer"]) {
                    viewController = [[QDCAShapeLoadingViewController alloc] init];
                }
                else if ([title isEqualToString:@"Animation For CAReplicatorLayer"]) {
                    viewController = [[QDReplicatorLayerViewController alloc] init];
                }
                else if ([title isEqualToString:@"水波纹"]) {
                    viewController = [[QDRippleAnimationViewController alloc] init];
                }
                else if ([title isEqualToString:@"Animation Curves"]) {
                    viewController = [[QDAnimationCurvesViewController alloc] init];
                }
                viewController.title = title;
                [weakSelf.navigationController pushViewController:viewController animated:YES];
            };
            vc;
        });
    } else if ([title isEqualToString:@"Log Manager"]) {
        viewController = [[QMUILogManagerViewController alloc] init];
        ((QMUILogManagerViewController *)viewController).formatLogNameForSortingBlock = ^NSString *(NSString *logName) {
            NSString *projectPrefix = @"QMUI";
            if ([logName hasPrefix:projectPrefix]) {
                return [logName substringFromIndex:projectPrefix.length];
            }
            return logName;
        };
    } else if ([title isEqualToString:@"Interactive Debugger"]) {
        viewController = [[QDInteractiveDebugViewController alloc] init];
    } else if ([title isEqualToString:@"UINavigationBar Smooth Effect"]) {
        viewController = [[QDNavigationBarSmoothEffectViewController alloc] init];
    } else if ([title isEqualToString:@"UINavigationBar Bottom Accessory"]) {
        viewController = [[QDNavigationBottomAccessoryViewController alloc] init];
    } else if ([title isEqualToString:@"Custom BackBarButtonItem"]) {
        viewController = [[QDBackBarButtonViewController alloc] init];
    } else if ([title isEqualToString:@"Dropdown Notification"]) {
        viewController = [[QDDropdownNotificationViewController alloc] init];
    }
    // 调试验证 section
    else if ([title isEqualToString:@"Liquid Glass Controls"]) {
        viewController = [[QDLiquidGlassControlsViewController alloc] init];
    } else if ([title isEqualToString:@"UIMenu"]) {
        viewController = [[QDMenuViewController alloc] init];
    } else if ([title isEqualToString:@"UITab vs UITabBarItem"]) {
        viewController = [[QDTabAPIViewController alloc] init];
    } else if ([title isEqualToString:@"UINavigationBar Overflow Items"]) {
        viewController = [[QDNavigationBarOverflowViewController alloc] init];
    }
    viewController.title = title;
    [self.navigationController pushViewController:viewController animated:YES];
}

- (void)didInitialize {
    [super didInitialize];
    self.title = @"Lab";
}

- (void)setupNavigationItems {
    [super setupNavigationItems];
    self.navigationItem.rightBarButtonItem = [UIBarButtonItem qmui_itemWithImage:UIImageMake(@"icon_nav_about") target:self action:@selector(handleAboutItemEvent)];
    AddAccessibilityLabel(self.navigationItem.rightBarButtonItem, @"打开关于界面");
}

- (void)handleAboutItemEvent {
    QDAboutViewController *viewController = [[QDAboutViewController alloc] init];
    [self.navigationController pushViewController:viewController animated:YES];
}

@end
