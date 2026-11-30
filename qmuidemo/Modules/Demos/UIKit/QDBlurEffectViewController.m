//
//  QDBlurEffectViewController.m
//  qmuidemo
//
//  Created by molice on 2021/11/26.
//  Copyright © 2021 QMUI Team. All rights reserved.
//

#import "QDBlurEffectViewController.h"

@interface QDBlurEffectViewController ()

@property(nonatomic, strong) UIScrollView *scrollView;
@property(nonatomic, strong) UIImageView *contentImageView;
@property(nonatomic, strong) UIVisualEffectView *effectView;
@property(nonatomic, strong) UILabel *contentLabel;

@property(nonatomic, strong) UILabel *label1;
@property(nonatomic, strong) UISlider *slider1;

@property(nonatomic, strong) UILabel *label2;
@property(nonatomic, strong) QMUIButton *button2;

@property(nonatomic, strong) UILabel *label3;
@property(nonatomic, strong) QMUIButton *button3;

@property(nonatomic, strong) UILabel *label4;
@property(nonatomic, strong) UILabel *detailLabel4;
@property(nonatomic, strong) QMUIButton *button4;
@property(nonatomic, strong) QMUIButton *button5;
@property(nonatomic, strong) QMUIButton *button6;

@property(nonatomic, strong) UIViewPropertyAnimator *animator;
@end

@implementation QDBlurEffectViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    
    // 演示项较多，尤其是第 4 节的渐变场景，用滚动容器保证小屏上也能完整看到所有操作
    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.alwaysBounceVertical = YES;
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;// 顶部的导航栏避让由 padding.top 自己处理，避免系统再叠加一次 inset
    [self.view addSubview:self.scrollView];
    
    self.contentImageView = [[UIImageView alloc] initWithImage:UIImageMake(@"image4")];
    self.contentImageView.contentMode = UIViewContentModeScaleAspectFill;
    self.contentImageView.clipsToBounds = YES;
    [self.scrollView addSubview:self.contentImageView];
    
    self.effectView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect qmui_effectWithBlurRadius:2]];
    [self.scrollView addSubview:self.effectView];
    
    self.contentLabel = [[UILabel alloc] qmui_initWithFont:UIFontBoldMake(32) textColor:UIColorWhite];
    self.contentLabel.textAlignment = NSTextAlignmentCenter;
    self.contentLabel.text = @"UIBlurEffect+QMUI";
    self.contentLabel.layer.qmui_shadow = [NSShadow qmui_shadowWithColor:UIColorBlack shadowOffset:CGSizeMake(1, 1) shadowRadius:6];
    [self.contentLabel sizeToFit];
    [self.effectView.contentView addSubview:self.contentLabel];
    
    self.label1 = [self generateLabel];
    [self.scrollView addSubview:self.label1];
    
    self.slider1 = [self generateSlider];
    self.slider1.minimumValue = 0;
    self.slider1.maximumValue = 40;
    [self.slider1 addTarget:self action:@selector(handleBlurRadiusChanged:) forControlEvents:UIControlEventValueChanged];
    [self.scrollView addSubview:self.slider1];
    self.slider1.value = 5;
    [self.slider1 sendActionsForControlEvents:UIControlEventValueChanged];
    
    self.label2 = [self generateLabel];
    self.label2.text = @"2. 支持精确指定磨砂颜色(系统每一种 UIBlurEffectStyle 都会带有默认的前景色，并且无法修改，这会导致我们无法精准设置自己的前景色)";
    [self.scrollView addSubview:self.label2];
    
    self.button2 = [QDUIHelper generateLightBorderedButton];
    [self.button2 setTitle:@"点击更换前景色" forState:UIControlStateNormal];
    [self.button2 addTarget:self action:@selector(handleForegroundColorEvent:) forControlEvents:UIControlEventTouchUpInside];
    self.button2.qmui_preventsRepeatedTouchUpInsideEvent = NO;// 为了方便展示效果
    [self.scrollView addSubview:self.button2];
    
    self.label3 = [self generateLabel];
    self.label3.text = @"3. 磨砂支持动画（系统能力，这里仅作展示用），也支持配合 UIGestureRecognizer 控制动画进度。";
    [self.scrollView addSubview:self.label3];
    
    self.button3 = [QDUIHelper generateLightBorderedButton];
    [self.button3 setTitle:@"开始动画" forState:UIControlStateNormal];
    [self.button3 setTitle:@"动画中..." forState:UIControlStateDisabled];
    [self.button3 addTarget:self action:@selector(handleAnimationEvent:) forControlEvents:UIControlEventTouchUpInside];
    [self.scrollView addSubview:self.button3];
    
    self.label4 = [self generateLabel];
    self.label4.text = @"4. 前景除了纯色，还支持垂直渐变。渐变与纯色互斥，后设置的生效。";
    [self.scrollView addSubview:self.label4];
    
    self.detailLabel4 = [self generateDetailLabel];
    self.detailLabel4.text = @"渐变置 nil 可回退到纯色；切换 Dark Mode 时颜色自动刷新；开启「降低透明度」后渐变各段颜色变为不透明。";
    [self.scrollView addSubview:self.detailLabel4];
    
    self.button4 = [QDUIHelper generateLightBorderedButton];
    [self.button4 setTitle:@"设置垂直渐变" forState:UIControlStateNormal];
    [self.button4 addTarget:self action:@selector(handleGradientEvent:) forControlEvents:UIControlEventTouchUpInside];
    self.button4.qmui_preventsRepeatedTouchUpInsideEvent = NO;// 为了方便展示效果
    [self.scrollView addSubview:self.button4];
    
    self.button5 = [QDUIHelper generateLightBorderedButton];
    [self.button5 setTitle:@"置 nil 回退纯色" forState:UIControlStateNormal];
    [self.button5 addTarget:self action:@selector(handleClearGradientEvent:) forControlEvents:UIControlEventTouchUpInside];
    self.button5.qmui_preventsRepeatedTouchUpInsideEvent = NO;// 为了方便展示效果
    [self.scrollView addSubview:self.button5];
    
    // 用导航栏上的磨砂验证 bar 层的透传，离开本页时会恢复
    self.button6 = [QDUIHelper generateLightBorderedButton];
    [self.button6 setTitle:@"给导航栏设置渐变" forState:UIControlStateNormal];
    [self.button6 addTarget:self action:@selector(handleNavigationBarGradientEvent:) forControlEvents:UIControlEventTouchUpInside];
    self.button6.qmui_preventsRepeatedTouchUpInsideEvent = NO;// 为了方便展示效果
    [self.scrollView addSubview:self.button6];
}

- (void)dealloc {
    [self.animator stopAnimation:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    
    // 导航栏是全局共用的，离开本页时把磨砂的前景色、渐变都清掉，避免影响其他页面
    UINavigationBar *navigationBar = self.navigationController.navigationBar;
    if (navigationBar) {
        navigationBar.qmui_effectForegroundGradientColors = nil;
        navigationBar.qmui_effectForegroundGradientLocations = nil;
        navigationBar.qmui_effectForegroundColor = nil;
    }
}

- (void)handleBlurRadiusChanged:(UISlider *)slider {
    CGFloat radius = slider.value;
    self.effectView.effect = [UIBlurEffect qmui_effectWithBlurRadius:radius];
    self.label1.text = [NSString stringWithFormat:@"1. 支持精确指定模糊半径(当前%.2f)", radius];
    [self.view setNeedsLayout];
}

- (void)handleForegroundColorEvent:(QMUIButton *)button {
    UIColor *color = [QDCommonUI.randomThemeColor colorWithAlphaComponent:.3];
    self.effectView.qmui_foregroundColor = color;
}

- (void)handleAnimationEvent:(QMUIButton *)button {
    [self.animator stopAnimation:YES];
    self.effectView.effect = nil;
    self.animator = [[UIViewPropertyAnimator alloc] initWithDuration:3 curve:UIViewAnimationCurveEaseInOut animations:^{
        self.effectView.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleLight];
    }];
    __weak __typeof(self)weakSelf = self;
    [self.animator addCompletion:^(UIViewAnimatingPosition finalPosition) {
        weakSelf.button3.enabled = YES;
    }];
    [self.animator startAnimation];
    self.button3.enabled = NO;
}

- (void)handleGradientEvent:(QMUIButton *)button {
    // 渐变各段颜色需要半透明，才能透出背后的磨砂
    self.effectView.qmui_foregroundGradientColors = [self gradientColors];
    self.effectView.qmui_foregroundGradientLocations = @[@0, @0.5, @1];
    self.effectView.qmui_foregroundGradientStartPoint = CGPointMake(0.5, 0);
    self.effectView.qmui_foregroundGradientEndPoint = CGPointMake(0.5, 1);
}

- (void)handleClearGradientEvent:(QMUIButton *)button {
    // 渐变置 nil 后，qmui_foregroundColor 会重新生效；若纯色也为空，则前景 layer 隐藏，露出系统原本的磨砂
    self.effectView.qmui_foregroundGradientColors = nil;
    [self handleForegroundColorEvent:button];
}

- (void)handleNavigationBarGradientEvent:(QMUIButton *)button {
    UINavigationBar *navigationBar = self.navigationController.navigationBar;
    if (!navigationBar) return;
    
    // 磨砂要能显示出来，backgroundImage、barTintColor 都得为空
    [navigationBar setBackgroundImage:nil forBarMetrics:UIBarMetricsDefault];
    navigationBar.barTintColor = nil;
    
    if (!navigationBar.qmui_effect) {
        navigationBar.qmui_effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleLight];
    }
    navigationBar.qmui_effectForegroundGradientColors = [self gradientColors];
    navigationBar.qmui_effectForegroundGradientLocations = @[@0, @0.5, @1];
    navigationBar.qmui_effectForegroundGradientStartPoint = CGPointMake(0.5, 0);
    navigationBar.qmui_effectForegroundGradientEndPoint = CGPointMake(0.5, 1);
}

/// 界面色 + 主题色，切换 Dark Mode 时由 QMUITheme 重新解析，用于验证渐变颜色能否跟随主题刷新
- (NSArray<UIColor *> *)gradientColors {
    return @[[UIColor.qd_backgroundColor colorWithAlphaComponent:.9],
             [UIColor.qd_tintColor colorWithAlphaComponent:.2],
             [UIColor.qd_tintColor colorWithAlphaComponent:.6]];
}

- (UILabel *)generateLabel {
    UILabel *label = [[UILabel alloc] qmui_initWithFont:UIFontMake(14) textColor:UIColor.qd_mainTextColor];
    label.qmui_lineHeight = 20;
    label.numberOfLines = 0;
    return label;
}

- (UILabel *)generateDetailLabel {
    UILabel *label = [[UILabel alloc] qmui_initWithFont:UIFontMake(12) textColor:UIColor.qd_descriptionTextColor];
    label.qmui_lineHeight = 17;
    label.numberOfLines = 0;
    return label;
}

- (UISlider *)generateSlider {
    UISlider *slider = [[UISlider alloc] init];
    slider.minimumTrackTintColor = UIColor.qd_tintColor;
    slider.maximumTrackTintColor = UIColor.qd_separatorColor;
    slider.qmui_trackHeight = 1;// 支持修改背后导轨的高度
    slider.qmui_thumbColor = slider.minimumTrackTintColor;
    slider.qmui_thumbSize = CGSizeMake(14, 14);
    return slider;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    
    CGRect bounds = self.view.bounds;
    self.scrollView.frame = bounds;
    
    CGFloat sectionSpacing = 32;     // 各演示项之间
    CGFloat controlSpacing = 16;     // 说明文字与下方控件之间
    CGFloat buttonSpacing = 12;      // 同组按钮之间
    CGFloat buttonHeight = 40;
    UIEdgeInsets padding = UIEdgeInsetsMake(self.qmui_navigationBarMaxYInViewCoordinator + 24, 24, 24 + self.view.safeAreaInsets.bottom, 24);
    CGFloat minY = padding.top;
    CGFloat contentWidth = CGRectGetWidth(bounds) - UIEdgeInsetsGetHorizontalValue(padding);
    
    self.contentImageView.frame = CGRectMake(padding.left, minY, contentWidth, 120);
    self.effectView.frame = self.contentImageView.frame;
    self.contentLabel.center = CGPointMake(CGRectGetWidth(self.effectView.bounds) / 2, CGRectGetHeight(self.effectView.bounds) / 2);
    minY = CGRectGetMaxY(self.effectView.frame) + sectionSpacing;
    
    self.label1.frame = CGRectMake(padding.left, minY, contentWidth, QMUIViewSelfSizingHeight);
    self.slider1.frame = CGRectMake(padding.left, CGRectGetMaxY(self.label1.frame) + controlSpacing, contentWidth, QMUIViewSelfSizingHeight);
    minY = CGRectGetMaxY(self.slider1.frame) + sectionSpacing;
    
    self.label2.frame = CGRectMake(padding.left, minY, contentWidth, QMUIViewSelfSizingHeight);
    self.button2.frame = CGRectMake(padding.left, CGRectGetMaxY(self.label2.frame) + controlSpacing, contentWidth, buttonHeight);
    minY = CGRectGetMaxY(self.button2.frame) + sectionSpacing;
    
    self.label3.frame = CGRectMake(padding.left, minY, contentWidth, QMUIViewSelfSizingHeight);
    self.button3.frame = CGRectMake(padding.left, CGRectGetMaxY(self.label3.frame) + controlSpacing, contentWidth, buttonHeight);
    minY = CGRectGetMaxY(self.button3.frame) + sectionSpacing;
    
    self.label4.frame = CGRectMake(padding.left, minY, contentWidth, QMUIViewSelfSizingHeight);
    minY = CGRectGetMaxY(self.label4.frame) + 8;
    self.detailLabel4.frame = CGRectMake(padding.left, minY, contentWidth, QMUIViewSelfSizingHeight);
    minY = CGRectGetMaxY(self.detailLabel4.frame) + controlSpacing;
    
    // 三个按钮排成「两列 + 整行」：前两个是一组互斥操作（设置渐变 / 回退纯色），第三个是独立的导航栏场景，避免三条整宽横条堆在一起
    CGFloat buttonWidth = (contentWidth - buttonSpacing) / 2;
    self.button4.frame = CGRectMake(padding.left, minY, buttonWidth, buttonHeight);
    self.button5.frame = CGRectMake(CGRectGetMaxX(self.button4.frame) + buttonSpacing, minY, buttonWidth, buttonHeight);
    minY = CGRectGetMaxY(self.button4.frame) + buttonSpacing;
    self.button6.frame = CGRectMake(padding.left, minY, contentWidth, buttonHeight);
    
    self.scrollView.contentSize = CGSizeMake(CGRectGetWidth(bounds), CGRectGetMaxY(self.button6.frame) + padding.bottom);
}

@end
