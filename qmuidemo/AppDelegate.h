//
//  AppDelegate.h
//  qmuidemo
//
//  Created by QMUI Team on 15/4/13.
//  Copyright (c) 2015年 QMUI Team. All rights reserved.
//

#import <UIKit/UIKit.h>

@interface AppDelegate : UIResponder <UIApplicationDelegate>

/// 使用 UIScene 生命周期后，window 由 SceneDelegate 创建并同步到这里，以兼容 QMUI 内部对 UIApplication.sharedApplication.delegate.window 的依赖
@property(strong, nonatomic) UIWindow *window;

@end
