//
//  QDCurrentViewControllerIndicator.h
//  qmuidemo
//
//  Created by QMUI Team on 2026/10/26.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/**
 在界面上显示一个悬浮的 label，用于展示当前可见的 UIViewController 的类名，方便调试时快速确认当前界面对应的是哪个类。
 
 - label 可以上下拖动，拖动后的位置会被记录下来，下次启动 App 时恢复到上一次的位置。
 - label 左右始终保持水平居中。
 - 单击 label 不会拦截事件，点击会穿透到下方的界面上，只有拖动时才会响应手势。
 */
@interface QDCurrentViewControllerIndicator : NSObject

/// 在指定的 window 上开启当前界面 vc 名称的展示，同一个 window 重复调用不会产生副作用
+ (void)showWithAppWindow:(UIWindow *)appWindow;

@end

NS_ASSUME_NONNULL_END
