//
//  QDCurrentViewControllerIndicator.m
//  qmuidemo
//
//  Created by QMUI Team on 2026/10/26.
//

#import "QDCurrentViewControllerIndicator.h"
#import <QMUIKit/QMUIKit.h>
#import <objc/runtime.h>

static NSString * const kUserDefaultsKeyOffsetY = @"QDCurrentViewControllerIndicatorOffsetY";
static const CGFloat kHorizontalMargin = 16;// label 距离屏幕左右边缘的最小间距
static const CGFloat kVerticalMargin = 4;// label 可拖动范围与 safeArea 之间的间距
/**
 label 可拖动范围与屏幕物理上下边缘的最小间距。
 
 屏幕最顶部和最底部的一小段区域是系统的手势响应区（顶部下拉出通知中心/控制中心、底部上滑回主屏/切换 App），
 如果 label 被拖到那些位置，之后手指在 label 上的拖动会被系统手势抢走，导致 label 再也拖不动，所以这里要留出足够的间距。
 */
static const CGFloat kMinSpacingToScreenEdge = 80;
static const CGFloat kDefaultBottomSpacing = 60;// 没有记录过位置时，label 距离可拖动范围底部的距离
static const CGFloat kDraggingHitTestInset = -8;// 判断手势是否落在 label 上时，额外放大的响应范围

#pragma mark - QDCurrentViewControllerIndicatorWindow

/// 只用于展示 label 的 window，不接受任何触摸事件
@interface QDCurrentViewControllerIndicatorWindow : UIWindow
@end

@implementation QDCurrentViewControllerIndicatorWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    // 这个 window 永远不接受触摸，从而保证单击、滚动等事件都能正常传递给下层的界面，拖动 label 的手势是加在业务 window 上的，见 QDCurrentViewControllerIndicator
    return nil;
}

@end

#pragma mark - QDCurrentViewControllerIndicatorViewController

@interface QDCurrentViewControllerIndicatorViewController : UIViewController

@property(nonatomic, copy) void (^didLayoutSubviewsBlock)(void);
@end

@implementation QDCurrentViewControllerIndicatorViewController

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.didLayoutSubviewsBlock) {
        self.didLayoutSubviewsBlock();
    }
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    // 这个 window 不应该干预 App 的旋转方向，所以支持所有方向，跟随业务 window 旋转即可
    return UIInterfaceOrientationMaskAll;
}

@end

#pragma mark - QDCurrentViewControllerIndicator

@interface QDCurrentViewControllerIndicator ()<UIGestureRecognizerDelegate>

@property(nonatomic, weak) UIWindow *appWindow;
@property(nonatomic, strong) UIWindow *indicatorWindow;
@property(nonatomic, strong) QMUILabel *label;

/// label 顶部相对于 window 顶部的距离，当 hasStoredOffsetY 为 NO 时该值无意义
@property(nonatomic, assign) CGFloat offsetY;
@property(nonatomic, assign) BOOL hasStoredOffsetY;
@property(nonatomic, assign) CGFloat offsetYWhenBeganDragging;

/// 记录与拖动手势同时识别的其他手势，拖动真正开始后会把它们取消掉
@property(nonatomic, strong) NSHashTable<UIGestureRecognizer *> *simultaneousGestureRecognizers;
@end

@implementation QDCurrentViewControllerIndicator

#pragma mark - Public

+ (void)showWithAppWindow:(UIWindow *)appWindow {
    if (!appWindow.windowScene) return;
    
    static char kAssociatedObjectKey_indicator;
    if (objc_getAssociatedObject(appWindow, &kAssociatedObjectKey_indicator)) return;// 避免对同一个 window 重复创建
    
    QDCurrentViewControllerIndicator *indicator = [[self alloc] initWithAppWindow:appWindow];
    objc_setAssociatedObject(appWindow, &kAssociatedObjectKey_indicator, indicator, OBJC_ASSOCIATION_RETAIN_NONATOMIC);// 生命周期跟随业务 window
}

#pragma mark - Hook

+ (void)load {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // -[UIViewController viewDidAppear:]
        ExtendImplementationOfVoidMethodWithSingleArgument([UIViewController class], @selector(viewDidAppear:), BOOL, ^(UIViewController *selfObject, BOOL firstArgv) {
            [QDCurrentViewControllerIndicator setNeedsUpdateText];
        });
        
        // -[UIViewController viewDidDisappear:]
        ExtendImplementationOfVoidMethodWithSingleArgument([UIViewController class], @selector(viewDidDisappear:), BOOL, ^(UIViewController *selfObject, BOOL firstArgv) {
            [QDCurrentViewControllerIndicator setNeedsUpdateText];
        });
    });
}

#pragma mark - Life Cycle

- (instancetype)initWithAppWindow:(UIWindow *)appWindow {
    if (self = [super init]) {
        _appWindow = appWindow;
        _simultaneousGestureRecognizers = [NSHashTable weakObjectsHashTable];
        
        NSNumber *storedOffsetY = [NSUserDefaults.standardUserDefaults objectForKey:kUserDefaultsKeyOffsetY];
        _hasStoredOffsetY = storedOffsetY != nil;
        _offsetY = storedOffsetY.doubleValue;
        
        [self setupIndicatorWindow];
        [self setupPanGestureRecognizer];
        [[self class] registerIndicator:self];
        [[self class] setNeedsUpdateText];
    }
    return self;
}

- (void)setupIndicatorWindow {
    // 这里刻意使用固定的颜色而不是跟随 App 主题的颜色，因为 label 是悬浮在任意界面之上的调试浮层，需要在浅色、深色、图片预览等各种背景下都能看清，跟随主题反而会导致在 Dark Mode 下与界面背景融为一体
    self.label = [[QMUILabel alloc] qmui_initWithFont:UIFontMake(12) textColor:UIColorWhite];
    self.label.contentEdgeInsets = UIEdgeInsetsMake(4, 8, 4, 8);
    self.label.backgroundColor = [UIColor colorWithWhite:0 alpha:.85];// 深色背景 + 白色文字，保证文字本身在任何背景下都是高对比度的
    self.label.textAlignment = NSTextAlignmentCenter;
    self.label.lineBreakMode = NSLineBreakByTruncatingMiddle;
    self.label.layer.cornerRadius = 4;
    self.label.layer.borderWidth = 1;
    self.label.layer.borderColor = [UIColor colorWithWhite:1 alpha:.4].CGColor;// Dark Mode 下深色的背板会与界面背景融为一体，所以用一个浅色描边把 label 的边界勾出来，也便于看出它是可拖动的浮层
    self.label.clipsToBounds = YES;
    self.label.hidden = YES;// 等拿到 vc 名称后再显示
    
    QDCurrentViewControllerIndicatorViewController *viewController = [[QDCurrentViewControllerIndicatorViewController alloc] init];
    viewController.view.backgroundColor = nil;
    [viewController.view addSubview:self.label];
    __weak __typeof(self)weakSelf = self;
    viewController.didLayoutSubviewsBlock = ^{
        [weakSelf layoutLabel];// 屏幕旋转、分屏等场景下重新布局
    };
    
    UIWindow *indicatorWindow = [[QDCurrentViewControllerIndicatorWindow alloc] initWithWindowScene:self.appWindow.windowScene];
    indicatorWindow.windowLevel = UIWindowLevelStatusBar + 1;// 保证在业务界面、QMUITips、UIAlertController 等之上
    indicatorWindow.backgroundColor = nil;
    // 这个 window 盖住了整个屏幕且位于最顶层，会满足系统“由该 window 的 rootViewController 决定 statusBar 样式”的条件，从而让业务界面丢失对 statusBar 的控制权，所以这里要明确声明不接管 statusBar
    indicatorWindow.qmui_capturesStatusBarAppearance = NO;
    indicatorWindow.rootViewController = viewController;
    indicatorWindow.hidden = NO;// 不用 makeKeyAndVisible，避免抢走业务 window 的 key 状态
    self.indicatorWindow = indicatorWindow;
}

#pragma mark - Layout

- (void)layoutLabel {
    UIView *containerView = self.indicatorWindow.rootViewController.view;
    CGFloat maxWidth = CGRectGetWidth(containerView.bounds) - kHorizontalMargin * 2;
    if (maxWidth <= 0) return;
    
    CGSize size = [self.label sizeThatFits:CGSizeMake(maxWidth, CGFLOAT_MAX)];
    size.width = MIN(ceil(size.width), maxWidth);
    size.height = ceil(size.height);
    self.label.frame = CGRectMake(CGFloatGetCenter(CGRectGetWidth(containerView.bounds), size.width), [self validatedOffsetYWithLabelHeight:size.height], size.width, size.height);
}

/// 把 offsetY 修正到当前 window 内的合法范围
- (CGFloat)validatedOffsetYWithLabelHeight:(CGFloat)labelHeight {
    UIView *containerView = self.indicatorWindow.rootViewController.view;
    UIEdgeInsets safeAreaInsets = containerView.safeAreaInsets;
    CGFloat containerHeight = CGRectGetHeight(containerView.bounds);
    
    // 同时避开 safeArea 和屏幕上下边缘的系统手势区，两者取更严格的那个
    CGFloat minOffsetY = MAX(safeAreaInsets.top + kVerticalMargin, kMinSpacingToScreenEdge);
    CGFloat maxOffsetY = MIN(containerHeight - safeAreaInsets.bottom - kVerticalMargin, containerHeight - kMinSpacingToScreenEdge) - labelHeight;
    
    if (maxOffsetY < minOffsetY) {
        // 可视区域太矮（例如横屏、分屏）导致上下两边的限制范围重叠，此时放弃系统手势区的限制，只保证不超出 safeArea
        minOffsetY = safeAreaInsets.top + kVerticalMargin;
        maxOffsetY = MAX(minOffsetY, containerHeight - safeAreaInsets.bottom - kVerticalMargin - labelHeight);
    }
    
    if (!self.hasStoredOffsetY) {
        return MAX(minOffsetY, maxOffsetY - kDefaultBottomSpacing);// 默认显示在可拖动范围内偏下的位置
    }
    return MAX(minOffsetY, MIN(maxOffsetY, self.offsetY));
}

#pragma mark - Dragging

- (void)setupPanGestureRecognizer {
    // 手势加在业务 window 上而不是 label 上，这样手指按下时事件依然由下层界面正常处理（单击不会被拦截），只有移动到足以触发 pan 手势时才会开始拖动 label
    UIPanGestureRecognizer *panGestureRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanGestureRecognizer:)];
    panGestureRecognizer.delegate = self;
    [self.appWindow addGestureRecognizer:panGestureRecognizer];
}

- (void)handlePanGestureRecognizer:(UIPanGestureRecognizer *)panGestureRecognizer {
    switch (panGestureRecognizer.state) {
        case UIGestureRecognizerStateBegan: {
            self.offsetYWhenBeganDragging = CGRectGetMinY(self.label.frame);
            [self cancelSimultaneousGestureRecognizers];
            [self updateOffsetYWithPanGestureRecognizer:panGestureRecognizer];
        }
            break;
        case UIGestureRecognizerStateChanged: {
            [self updateOffsetYWithPanGestureRecognizer:panGestureRecognizer];
        }
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            self.offsetY = CGRectGetMinY(self.label.frame);// 存储被修正过的值，避免记录到超出屏幕的位置
            [NSUserDefaults.standardUserDefaults setObject:@(self.offsetY) forKey:kUserDefaultsKeyOffsetY];
            [self.simultaneousGestureRecognizers removeAllObjects];
        }
            break;
        default:
            break;
    }
}

- (void)updateOffsetYWithPanGestureRecognizer:(UIPanGestureRecognizer *)panGestureRecognizer {
    self.hasStoredOffsetY = YES;
    self.offsetY = self.offsetYWhenBeganDragging + [panGestureRecognizer translationInView:self.appWindow].y;
    [self layoutLabel];
}

/// 拖动开始后立即取消下层界面正在响应的手势（例如 UIScrollView 的滚动），避免拖动 label 时列表也跟着滚动
- (void)cancelSimultaneousGestureRecognizers {
    for (UIGestureRecognizer *gestureRecognizer in self.simultaneousGestureRecognizers.allObjects) {
        if (gestureRecognizer.state == UIGestureRecognizerStateBegan || gestureRecognizer.state == UIGestureRecognizerStateChanged) {
            gestureRecognizer.enabled = NO;
            gestureRecognizer.enabled = YES;
        }
    }
    [self.simultaneousGestureRecognizers removeAllObjects];
}

#pragma mark - <UIGestureRecognizerDelegate>

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (self.label.hidden) return NO;
    
    // 只有手势的起点落在 label 上时才允许拖动，其他位置的手势不做任何干预
    UIView *containerView = self.indicatorWindow.rootViewController.view;
    CGPoint location = [containerView convertPoint:[gestureRecognizer locationInView:self.appWindow] fromView:self.appWindow];
    return CGRectContainsPoint(CGRectInset(self.label.frame, kDraggingHitTestInset, kDraggingHitTestInset), location);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    // 允许与下层界面的手势同时识别，否则在列表上拖动 label 时手势容易被列表的滚动手势抢走；真正开始拖动后会在 cancelSimultaneousGestureRecognizers 里把它们取消掉
    [self.simultaneousGestureRecognizers addObject:otherGestureRecognizer];
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return NO;
}

#pragma mark - Text

+ (NSHashTable<QDCurrentViewControllerIndicator *> *)indicators {
    static NSHashTable<QDCurrentViewControllerIndicator *> *indicators = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        indicators = [NSHashTable weakObjectsHashTable];
    });
    return indicators;
}

+ (void)registerIndicator:(QDCurrentViewControllerIndicator *)indicator {
    [[self indicators] addObject:indicator];
}

+ (void)setNeedsUpdateText {
    // 一次界面切换会触发多个 vc 的生命周期方法，所以这里合并到下一个事件循环再统一更新，此时界面层级也已经稳定
    static BOOL isUpdateScheduled = NO;
    if (isUpdateScheduled) return;
    isUpdateScheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        isUpdateScheduled = NO;
        for (QDCurrentViewControllerIndicator *indicator in [self indicators].allObjects) {
            [indicator updateText];
        }
    });
}

- (void)updateText {
    UIViewController *visibleViewController = [self.appWindow.rootViewController qmui_visibleViewControllerIfExist];
    NSString *text = visibleViewController ? NSStringFromClass(visibleViewController.class) : nil;
    if (self.label.text == text || [self.label.text isEqualToString:text]) return;
    
    self.label.text = text;
    self.label.hidden = !text.length;
    [self layoutLabel];
}

@end
